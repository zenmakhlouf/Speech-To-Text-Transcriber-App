from faster_whisper import WhisperModel

# Initialize the model (you can choose different sizes)
model_size = "base"  # Options: tiny, base, small, medium, large-v1, large-v2, large-v3
model = WhisperModel(model_size, device="cpu", compute_type="int8")

# Transcribe your WAV file
segments, info = model.transcribe("zen.m4a")

# Print the detected language and probability
print(f"Detected language '{info.language}' with probability {info.language_probability}")

# Print the transcription
for segment in segments:
    print(f"[{segment.start:.2f}s -> {segment.end:.2f}s] {segment.text}")