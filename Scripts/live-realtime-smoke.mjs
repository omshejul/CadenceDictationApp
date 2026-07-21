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
const wavePath = join(fixtureDirectory, "speech.wav");
let socket;

try {
  execFileSync("say", ["-o", sourcePath, "Cadence live transcription test."], { stdio: "ignore" });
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
  execFileSync(
    "ffmpeg",
    ["-loglevel", "error", "-y", "-i", sourcePath, "-ac", "1", "-ar", "24000", wavePath],
    { stdio: "ignore" },
  );

  const audio = readFileSync(pcmPath);
  socket = new WebSocket(
    "wss://api.openai.com/v1/realtime?intent=transcription",
    { headers: { Authorization: `Bearer ${key}` } },
  );

  const transcript = await new Promise((resolve, reject) => {
    const timeout = setTimeout(() => reject(new Error("Realtime transcript timed out.")), 30000);

    socket.addEventListener("open", () => {
      socket.send(
        JSON.stringify({
          type: "session.update",
          session: {
            type: "transcription",
            audio: {
              input: {
                format: { type: "audio/pcm", rate: 24000 },
                transcription: { model: "gpt-realtime-whisper", language: "en", delay: "xhigh" },
                noise_reduction: { type: "far_field" },
                turn_detection: null,
              },
            },
          },
        }),
      );
      for (let offset = 0; offset < audio.length; offset += 12000) {
        socket.send(
          JSON.stringify({
            type: "input_audio_buffer.append",
            audio: audio.subarray(offset, offset + 12000).toString("base64"),
          }),
        );
      }
      socket.send(JSON.stringify({ type: "input_audio_buffer.commit" }));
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
      if (event.type === "conversation.item.input_audio_transcription.completed") {
        clearTimeout(timeout);
        resolve(event.transcript ?? "");
      }
    });
    socket.addEventListener("error", () => {
      clearTimeout(timeout);
      reject(new Error("Realtime WebSocket connection failed."));
    });
  });

  socket.close();
  socket = undefined;
  if (!transcript.toLowerCase().includes("cadence")) {
    throw new Error("Realtime transcript did not preserve the fixture keyword.");
  }
  process.stdout.write("OpenAI Realtime live smoke passed (synthetic 24 kHz PCM transcript).\n");

  const accuracyBody = new FormData();
  accuracyBody.append("model", "gpt-4o-transcribe");
  accuracyBody.append("language", "en");
  accuracyBody.append("response_format", "json");
  accuracyBody.append("temperature", "0");
  accuracyBody.append("file", new Blob([readFileSync(wavePath)], { type: "audio/wav" }), "cadence.wav");
  const accuracyResponse = await fetch("https://api.openai.com/v1/audio/transcriptions", {
    method: "POST",
    headers: { Authorization: `Bearer ${key}` },
    body: accuracyBody,
  });
  const accuracyPayload = await accuracyResponse.json();
  if (!accuracyResponse.ok) {
    throw new Error(
      `High-accuracy audio provider error: ${accuracyResponse.status} ${accuracyPayload.error?.code ?? "unknown"}.`,
    );
  }
  if (!String(accuracyPayload.text ?? "").toLowerCase().includes("cadence")) {
    throw new Error("High-accuracy audio transcript did not preserve the fixture keyword.");
  }
  process.stdout.write("OpenAI high-accuracy final transcription live smoke passed.\n");
} catch (error) {
  process.stderr.write(`${error.message}\n`);
  process.exitCode = 1;
} finally {
  socket?.close();
  rmSync(fixtureDirectory, { recursive: true, force: true });
}
