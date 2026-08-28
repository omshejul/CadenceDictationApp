import { execFileSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

const key = process.env.OPENAI_API_KEY;
if (!key) {
  process.stderr.write("OPENAI_API_KEY is required for the Realtime live smoke test.\n");
  process.exit(2);
}

const fixtureDirectory = mkdtempSync(join(tmpdir(), "cadence-realtime-"));
const sourcePath = join(fixtureDirectory, "speech.aiff");
const pcmPath = join(fixtureDirectory, "speech.pcm");
let socket;

try {
  execFileSync(
    "say",
    [
      "-o",
      sourcePath,
      "Cadence live transcription test. The visible transcript should finish with the word sunflower.",
    ],
    { stdio: "ignore" },
  );
  execFileSync(
    "ffmpeg",
    [
      "-loglevel",
      "error",
      "-y",
      "-i",
      sourcePath,
      "-f",
      "s16le",
      "-acodec",
      "pcm_s16le",
      "-ac",
      "1",
      "-ar",
      "24000",
      pcmPath,
    ],
    { stdio: "ignore" },
  );
  const audio = readFileSync(pcmPath);
  socket = new WebSocket(
    "wss://api.openai.com/v1/realtime?intent=transcription",
    { headers: { Authorization: `Bearer ${key}` } },
  );

  const result = await new Promise((resolve, reject) => {
    const timeout = setTimeout(() => reject(new Error("Realtime transcript timed out.")), 30000);
    let commitStartedAt;
    let streamedTranscript = "";
    let sawDeltaBeforeCommit = false;
    let settled = false;
    let phase = "live handshake";

    const complete = (transcript, source) => {
      if (settled) return;
      settled = true;
      clearTimeout(timeout);
      resolve({
        transcript,
        source,
        sawDeltaBeforeCommit,
        commitLatencyMilliseconds: performance.now() - commitStartedAt,
      });
    };

    const commitAudio = () => {
      phase = "committed";
      socket.send(JSON.stringify({ type: "input_audio_buffer.commit" }));
    };

    const streamAudio = async () => {
      phase = "streaming";
      for (let offset = 0; offset < audio.length; offset += 12000) {
        socket.send(
          JSON.stringify({
            type: "input_audio_buffer.append",
            audio: audio.subarray(offset, offset + 12000).toString("base64"),
          }),
        );
        await new Promise((resume) => setTimeout(resume, 250));
      }
      commitStartedAt = performance.now();
      phase = "commit handshake";
      socket.send(
        JSON.stringify({
          type: "session.update",
          session: {
            type: "transcription",
            audio: {
              input: {
                format: { type: "audio/pcm", rate: 24000 },
                transcription: { model: "gpt-transcribe", languages: ["en"] },
                noise_reduction: { type: "far_field" },
                turn_detection: null,
              },
            },
          },
        }),
      );
    };

    socket.addEventListener("open", () => {
      socket.send(
        JSON.stringify({
          type: "session.update",
          session: {
            type: "transcription",
            audio: {
              input: {
                format: { type: "audio/pcm", rate: 24000 },
                transcription: { model: "gpt-live-transcribe", languages: ["en"], delay: "minimal" },
                noise_reduction: { type: "far_field" },
                turn_detection: null,
              },
            },
          },
        }),
      );
    });

    socket.addEventListener("message", (message) => {
      const event = JSON.parse(String(message.data));
      if (event.type === "error") {
        clearTimeout(timeout);
        const code = event.error?.code ?? "unknown";
        const parameter = event.error?.param ? ` parameter ${event.error.param}` : "";
        const message = event.error?.message ? ` ${event.error.message}` : "";
        reject(new Error(`Realtime provider error: ${code}${parameter}.${message}`));
        return;
      }
      if (event.type === "session.updated") {
        if (phase === "live handshake") void streamAudio();
        else if (phase === "commit handshake") commitAudio();
      }
      if (event.type === "conversation.item.input_audio_transcription.delta") {
        streamedTranscript += event.delta ?? "";
        if (commitStartedAt === undefined) sawDeltaBeforeCommit = true;
      }
      if (event.type === "conversation.item.input_audio_transcription.completed") {
        complete(event.transcript ?? streamedTranscript, "provider final");
      }
    });
    socket.addEventListener("error", () => {
      clearTimeout(timeout);
      reject(new Error("Realtime WebSocket connection failed."));
    });
  });

  socket.close();
  socket = undefined;
  if (!result.transcript.toLowerCase().includes("cadence")) {
    throw new Error("Realtime transcript did not preserve the fixture keyword.");
  }
  if (!result.transcript.toLowerCase().includes("sunflower")) {
    throw new Error("Realtime transcript did not preserve the final spoken word.");
  }
  if (!result.sawDeltaBeforeCommit) {
    throw new Error("Realtime transcript was not visible before commit.");
  }
  if (result.commitLatencyMilliseconds > 2500) {
    throw new Error(
      `Realtime committed transcript exceeded 2500 ms: ${Math.round(result.commitLatencyMilliseconds)} ms.`,
    );
  }
  process.stdout.write(
    `OpenAI Realtime live smoke passed (${Math.round(result.commitLatencyMilliseconds)} ms release-to-final on one connection).\n`,
  );
} catch (error) {
  process.stderr.write(`${error.message}\n`);
  process.exitCode = 1;
} finally {
  socket?.close();
  rmSync(fixtureDirectory, { recursive: true, force: true });
}
