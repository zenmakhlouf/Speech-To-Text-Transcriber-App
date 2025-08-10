from fastapi import FastAPI, UploadFile, File, HTTPException
from fastapi.responses import JSONResponse
from faster_whisper import WhisperModel
import tempfile
import os
import logging
from typing import Optional

# Configure logging
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

app = FastAPI(title="Audio Transcription API", version="1.0.0")

# Initialize the Whisper model globally (so it's loaded once)
MODEL_SIZE = "medium"  # You can change this to tiny, small, medium, large-v3
model = None

@app.on_event("startup")
async def startup_event():
    """Initialize the Whisper model on startup"""
    global model
    try:
        logger.info(f"Loading Whisper model: {MODEL_SIZE}")
        model = WhisperModel(MODEL_SIZE, device="cpu", compute_type="int8")
        logger.info("Model loaded successfully")
    except Exception as e:
        logger.error(f"Failed to load model: {e}")
        raise e

@app.post("/transcribe")
async def transcribe_audio(
    file: UploadFile = File(...),
    language: Optional[str] = None,
    beam_size: int = 5
):
    """
    Transcribe an audio file to text
    
    Args:
        file: Audio file (WAV, MP3, M4A, etc.)
        language: Optional language code (e.g., 'en', 'es', 'fr')
        beam_size: Beam size for decoding (higher = more accurate but slower)
    
    Returns:
        JSON response with transcribed text and metadata
    """
    if model is None:
        raise HTTPException(status_code=500, detail="Model not loaded")
    
    # Check file type
    allowed_types = [
        "audio/wav", "audio/mpeg", "audio/mp3", "audio/m4a", 
        "audio/ogg", "audio/flac", "audio/webm"
    ]
    
    if file.content_type not in allowed_types:
        raise HTTPException(
            status_code=400, 
            detail=f"Unsupported file type: {file.content_type}"
        )
    
    # Create a temporary file
    with tempfile.NamedTemporaryFile(delete=False, suffix=".wav") as temp_file:
        try:
            # Write uploaded file to temporary file
            contents = await file.read()
            temp_file.write(contents)
            temp_file_path = temp_file.name
            
            logger.info(f"Processing file: {file.filename}")
            
            # Transcribe the audio
            segments, info = model.transcribe(
                temp_file_path,
                beam_size=beam_size,
                language=language,
                condition_on_previous_text=False
            )
            
            # Extract segments and build response
            transcription_segments = []
            full_text = ""
            
            for segment in segments:
                segment_data = {
                    "start": round(segment.start, 2),
                    "end": round(segment.end, 2),
                    "text": segment.text.strip()
                }
                transcription_segments.append(segment_data)
                full_text += segment.text.strip() + " "
            
            # Prepare response
            response_data = {
                "filename": file.filename,
                "detected_language": info.language,
                "language_probability": round(info.language_probability, 3),
                "duration": round(info.duration, 2),
                "full_text": full_text.strip(),
                "segments": transcription_segments,
                "segment_count": len(transcription_segments)
            }
            
            logger.info(f"Transcription completed for {file.filename}")
            return JSONResponse(content=response_data)
            
        except Exception as e:
            logger.error(f"Error processing audio: {e}")
            raise HTTPException(status_code=500, detail=f"Error processing audio: {str(e)}")
        
        finally:
            # Clean up temporary file
            if os.path.exists(temp_file_path):
                os.unlink(temp_file_path)

@app.get("/")
async def root():
    """Health check endpoint"""
    return {"message": "Audio Transcription API is running"}

@app.get("/health")
async def health_check():
    """Health check with model status"""
    return {
        "status": "healthy" if model is not None else "unhealthy",
        "model_loaded": model is not None,
        "model_size": MODEL_SIZE
    }

if __name__ == "__main__":
    import uvicorn
    uvicorn.run(app, host="0.0.0.0", port=8000)
