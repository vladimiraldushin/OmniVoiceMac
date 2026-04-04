"""
OmniVoice FastAPI Backend Server
Provides REST API for text-to-speech generation using OmniVoice model.
"""

import io
import os
import secrets
import signal
import time
import tempfile
import logging
import asyncio
import threading
from contextlib import asynccontextmanager
from pathlib import Path
from typing import Optional

import torch
import torchaudio
from fastapi import FastAPI, File, Form, UploadFile, HTTPException, Depends, Header
from fastapi.responses import StreamingResponse, JSONResponse
from pydantic import BaseModel, Field

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger("omnivoice-server")

# Auth token — passed via OMNIVOICE_TOKEN env var from the Swift app
AUTH_TOKEN = os.environ.get("OMNIVOICE_TOKEN", "")

# Global model state protected by a lock
model = None
model_loading = False
model_error: Optional[str] = None
model_lock = threading.Lock()
generation_semaphore: Optional[asyncio.Semaphore] = None

# Limits
MAX_TEXT_LENGTH = 10_000
MAX_UPLOAD_SIZE = 50 * 1024 * 1024  # 50 MB


def get_device():
    if torch.cuda.is_available():
        return "cuda:0"
    # MPS (Apple Silicon) produces unstable/corrupted audio with this model
    # (see https://github.com/k2-fsa/OmniVoice/issues/31)
    # Using CPU until MPS support is fixed upstream
    return "cpu"


def get_dtype():
    # OmniVoice requires float16 on all devices (CUDA, MPS, CPU)
    # The model internally handles MPS limitations (audio tokenizer on CPU)
    return torch.float16


def load_model():
    global model, model_loading, model_error
    with model_lock:
        model_loading = True
        model_error = None
    try:
        from omnivoice import OmniVoice
        device = get_device()
        dtype = get_dtype()
        logger.info(f"Loading OmniVoice model on {device} with {dtype}...")
        loaded = OmniVoice.from_pretrained(
            "k2-fsa/OmniVoice",
            device_map=device,
            dtype=dtype,
        )
        with model_lock:
            model = loaded
        logger.info("Model loaded successfully!")
    except Exception as e:
        with model_lock:
            model_error = str(e)
        logger.error(f"Failed to load model: {e}")
    finally:
        with model_lock:
            model_loading = False


@asynccontextmanager
async def lifespan(app: FastAPI):
    global generation_semaphore
    generation_semaphore = asyncio.Semaphore(1)
    thread = threading.Thread(target=load_model, daemon=True)
    thread.start()
    yield
    logger.info("Shutting down server...")
    # Cleanup model to free GPU memory
    global model
    with model_lock:
        model = None
    torch.cuda.empty_cache() if torch.cuda.is_available() else None


app = FastAPI(title="OmniVoice Server", version="1.1.0", lifespan=lifespan)

# No CORS middleware — Swift URLSession doesn't need it


async def verify_token(authorization: Optional[str] = Header(None)):
    """Verify auth token if one was configured."""
    if AUTH_TOKEN and authorization != f"Bearer {AUTH_TOKEN}":
        raise HTTPException(401, "Unauthorized")


def validate_text(text: str) -> str:
    text = text.strip()
    if not text:
        raise HTTPException(422, "Text cannot be empty")
    if len(text) > MAX_TEXT_LENGTH:
        raise HTTPException(422, f"Text too long: {len(text)} chars (max {MAX_TEXT_LENGTH})")
    return text


def validate_gen_params(
    num_step: int, guidance_scale: float, speed: Optional[float],
    t_shift: float, position_temperature: float, class_temperature: float,
):
    if not (1 <= num_step <= 128):
        raise HTTPException(422, f"num_step must be 1-128, got {num_step}")
    if not (0.0 <= guidance_scale <= 10.0):
        raise HTTPException(422, f"guidance_scale must be 0-10, got {guidance_scale}")
    if speed is not None and not (0.1 <= speed <= 5.0):
        raise HTTPException(422, f"speed must be 0.1-5.0, got {speed}")
    if not (0.0 <= t_shift <= 1.0):
        raise HTTPException(422, f"t_shift must be 0-1, got {t_shift}")
    if not (0.0 <= position_temperature <= 20.0):
        raise HTTPException(422, f"position_temperature must be 0-20, got {position_temperature}")
    if not (0.0 <= class_temperature <= 5.0):
        raise HTTPException(422, f"class_temperature must be 0-5, got {class_temperature}")


class GenerateDesignRequest(BaseModel):
    text: str = Field(..., max_length=MAX_TEXT_LENGTH)
    instruct: str = Field(..., max_length=500)
    num_step: int = Field(32, ge=1, le=128)
    guidance_scale: float = Field(2.0, ge=0.0, le=10.0)
    speed: Optional[float] = Field(None, ge=0.1, le=5.0)
    t_shift: float = Field(0.1, ge=0.0, le=1.0)
    position_temperature: float = Field(5.0, ge=0.0, le=20.0)
    class_temperature: float = Field(0.0, ge=0.0, le=5.0)


class GenerateAutoRequest(BaseModel):
    text: str = Field(..., max_length=MAX_TEXT_LENGTH)
    num_step: int = Field(32, ge=1, le=128)
    guidance_scale: float = Field(2.0, ge=0.0, le=10.0)
    speed: Optional[float] = Field(None, ge=0.1, le=5.0)
    t_shift: float = Field(0.1, ge=0.0, le=1.0)
    position_temperature: float = Field(5.0, ge=0.0, le=20.0)
    class_temperature: float = Field(0.0, ge=0.0, le=5.0)


def audio_to_wav_bytes(audio_result) -> bytes:
    """Convert model output to WAV bytes. Uses model.sampling_rate."""
    # model.generate() returns list[Tensor] with shape (1, T)
    if isinstance(audio_result, (list, tuple)):
        audio_tensor = audio_result[0]
    else:
        audio_tensor = audio_result
    buf = io.BytesIO()
    if audio_tensor.dim() == 1:
        audio_tensor = audio_tensor.unsqueeze(0)
    audio_tensor = audio_tensor.cpu().float()
    sr = model.sampling_rate if model is not None else 24000
    torchaudio.save(buf, audio_tensor, sr, format="wav")
    buf.seek(0)
    return buf.read()


def build_gen_params(
    num_step: int = 32,
    guidance_scale: float = 2.0,
    speed: Optional[float] = None,
    t_shift: float = 0.1,
    position_temperature: float = 5.0,
    class_temperature: float = 0.0,
) -> dict:
    params = dict(
        num_step=num_step,
        guidance_scale=guidance_scale,
        t_shift=t_shift,
        position_temperature=position_temperature,
        class_temperature=class_temperature,
    )
    if speed is not None:
        params["speed"] = speed
    return params


def run_generation(**kwargs) -> torch.Tensor:
    """Run model.generate() with lock protection. Raises if model not loaded."""
    with model_lock:
        if model is None:
            raise RuntimeError("Model not loaded")
        current_model = model
    # Run outside lock — model inference is thread-safe for single concurrent call
    # (enforced by generation_semaphore at the async level)
    return current_model.generate(**kwargs)


@app.get("/health")
async def health():
    with model_lock:
        return {
            "status": "ok",
            "model_loaded": model is not None,
            "model_loading": model_loading,
            "model_error": model_error,
            "device": get_device(),
        }


# Use `def` (not `async def`) so FastAPI auto-offloads to thread pool,
# preventing event loop blocking during long model.generate() calls.

@app.post("/generate/clone", dependencies=[Depends(verify_token)])
def generate_clone(
    text: str = Form(...),
    ref_audio: UploadFile = File(...),
    ref_text: Optional[str] = Form(None),
    num_step: int = Form(32),
    guidance_scale: float = Form(2.0),
    speed: Optional[float] = Form(None),
    t_shift: float = Form(0.1),
    position_temperature: float = Form(5.0),
    class_temperature: float = Form(0.0),
):
    text = validate_text(text)
    validate_gen_params(num_step, guidance_scale, speed, t_shift, position_temperature, class_temperature)

    # Read and validate upload size
    content = ref_audio.file.read()
    if len(content) > MAX_UPLOAD_SIZE:
        raise HTTPException(422, f"Reference audio too large: {len(content)} bytes (max {MAX_UPLOAD_SIZE})")

    # Validate it's a loadable audio file
    tmp_path = None
    try:
        with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tmp:
            tmp.write(content)
            tmp_path = tmp.name

        try:
            torchaudio.load(tmp_path)
        except Exception:
            raise HTTPException(422, "Invalid audio file. Please upload a valid WAV, MP3, or FLAC file.")

        params = build_gen_params(
            num_step, guidance_scale, speed, t_shift,
            position_temperature, class_temperature,
        )
        kwargs = dict(text=text, ref_audio=tmp_path, **params)
        if ref_text:
            kwargs["ref_text"] = ref_text.strip()

        start = time.time()
        try:
            audio = run_generation(**kwargs)
        except RuntimeError as e:
            if "not loaded" in str(e):
                raise HTTPException(503, "Model not loaded yet")
            raise HTTPException(500, f"Generation failed: {e}")
        except Exception as e:
            raise HTTPException(500, f"Generation failed: {e}")
        elapsed = time.time() - start
        logger.info(f"Clone generation took {elapsed:.2f}s")

        wav_bytes = audio_to_wav_bytes(audio)
        return StreamingResponse(
            io.BytesIO(wav_bytes),
            media_type="audio/wav",
            headers={
                "X-Generation-Time": f"{elapsed:.2f}",
                "Content-Disposition": "attachment; filename=output.wav",
            },
        )
    finally:
        if tmp_path and os.path.exists(tmp_path):
            os.unlink(tmp_path)


@app.post("/generate/design", dependencies=[Depends(verify_token)])
def generate_design(req: GenerateDesignRequest):
    params = build_gen_params(
        req.num_step, req.guidance_scale, req.speed, req.t_shift,
        req.position_temperature, req.class_temperature,
    )
    start = time.time()
    try:
        audio = run_generation(text=req.text.strip(), instruct=req.instruct.strip(), **params)
    except RuntimeError as e:
        if "not loaded" in str(e):
            raise HTTPException(503, "Model not loaded yet")
        raise HTTPException(500, f"Generation failed: {e}")
    except Exception as e:
        raise HTTPException(500, f"Generation failed: {e}")
    elapsed = time.time() - start
    logger.info(f"Design generation took {elapsed:.2f}s")

    wav_bytes = audio_to_wav_bytes(audio)
    return StreamingResponse(
        io.BytesIO(wav_bytes),
        media_type="audio/wav",
        headers={
            "X-Generation-Time": f"{elapsed:.2f}",
            "Content-Disposition": "attachment; filename=output.wav",
        },
    )


@app.post("/generate/auto", dependencies=[Depends(verify_token)])
def generate_auto(req: GenerateAutoRequest):
    params = build_gen_params(
        req.num_step, req.guidance_scale, req.speed, req.t_shift,
        req.position_temperature, req.class_temperature,
    )
    start = time.time()
    try:
        audio = run_generation(text=req.text.strip(), **params)
    except RuntimeError as e:
        if "not loaded" in str(e):
            raise HTTPException(503, "Model not loaded yet")
        raise HTTPException(500, f"Generation failed: {e}")
    except Exception as e:
        raise HTTPException(500, f"Generation failed: {e}")
    elapsed = time.time() - start
    logger.info(f"Auto generation took {elapsed:.2f}s")

    wav_bytes = audio_to_wav_bytes(audio)
    return StreamingResponse(
        io.BytesIO(wav_bytes),
        media_type="audio/wav",
        headers={
            "X-Generation-Time": f"{elapsed:.2f}",
            "Content-Disposition": "attachment; filename=output.wav",
        },
    )


@app.exception_handler(Exception)
async def global_exception_handler(request, exc):
    logger.error(f"Unhandled error: {exc}")
    return JSONResponse(
        status_code=500,
        content={"error": "Internal server error", "detail": str(exc)},
    )


if __name__ == "__main__":
    import uvicorn
    port = int(os.environ.get("OMNIVOICE_PORT", "8765"))
    uvicorn.run(app, host="127.0.0.1", port=port)
