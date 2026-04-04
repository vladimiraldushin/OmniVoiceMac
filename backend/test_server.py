"""
Tests for OmniVoice FastAPI backend.
Run: pytest test_server.py -v
"""

import io
import os
import struct
import pytest
from unittest.mock import MagicMock, patch
import torch
import numpy as np

# Set auth token for tests
os.environ["OMNIVOICE_TOKEN"] = "test-token-123"

from fastapi.testclient import TestClient


def make_wav_bytes(duration_s: float = 0.1, sample_rate: int = 24000) -> bytes:
    """Generate minimal valid WAV file bytes."""
    num_samples = int(duration_s * sample_rate)
    samples = np.zeros(num_samples, dtype=np.int16)
    buf = io.BytesIO()
    # WAV header
    data_size = num_samples * 2
    buf.write(b"RIFF")
    buf.write(struct.pack("<I", 36 + data_size))
    buf.write(b"WAVE")
    buf.write(b"fmt ")
    buf.write(struct.pack("<I", 16))  # chunk size
    buf.write(struct.pack("<H", 1))  # PCM
    buf.write(struct.pack("<H", 1))  # mono
    buf.write(struct.pack("<I", sample_rate))
    buf.write(struct.pack("<I", sample_rate * 2))  # byte rate
    buf.write(struct.pack("<H", 2))  # block align
    buf.write(struct.pack("<H", 16))  # bits per sample
    buf.write(b"data")
    buf.write(struct.pack("<I", data_size))
    buf.write(samples.tobytes())
    return buf.getvalue()


# Mock the OmniVoice model before importing the app
mock_model = MagicMock()
mock_model.generate.return_value = torch.zeros(1, 24000)  # 1 second of silence


@pytest.fixture
def client():
    """Create test client with mocked model."""
    # We need to patch at the module level before creating the client
    with patch("server.model", mock_model), \
         patch("server.model_loading", False), \
         patch("server.model_error", None):
        from server import app
        with TestClient(app) as c:
            yield c


@pytest.fixture
def auth_headers():
    return {"Authorization": "Bearer test-token-123"}


class TestHealth:
    def test_health_returns_ok(self, client):
        resp = client.get("/health")
        assert resp.status_code == 200
        data = resp.json()
        assert data["status"] == "ok"
        assert "model_loaded" in data
        assert "model_loading" in data
        assert "device" in data

    def test_health_no_auth_required(self, client):
        # Health endpoint should work without auth
        resp = client.get("/health")
        assert resp.status_code == 200


class TestAuthentication:
    def test_generate_without_token_returns_401(self, client):
        resp = client.post("/generate/auto", json={"text": "hello"})
        assert resp.status_code == 401

    def test_generate_with_wrong_token_returns_401(self, client):
        resp = client.post(
            "/generate/auto",
            json={"text": "hello"},
            headers={"Authorization": "Bearer wrong-token"},
        )
        assert resp.status_code == 401

    def test_generate_with_correct_token(self, client, auth_headers):
        resp = client.post(
            "/generate/auto",
            json={"text": "hello"},
            headers=auth_headers,
        )
        assert resp.status_code == 200


class TestGenerateAuto:
    def test_valid_request(self, client, auth_headers):
        resp = client.post(
            "/generate/auto",
            json={"text": "Hello world"},
            headers=auth_headers,
        )
        assert resp.status_code == 200
        assert resp.headers["content-type"] == "audio/wav"
        assert "X-Generation-Time" in resp.headers

    def test_empty_text_returns_422(self, client, auth_headers):
        resp = client.post(
            "/generate/auto",
            json={"text": ""},
            headers=auth_headers,
        )
        assert resp.status_code == 422

    def test_text_too_long_returns_422(self, client, auth_headers):
        resp = client.post(
            "/generate/auto",
            json={"text": "a" * 10_001},
            headers=auth_headers,
        )
        assert resp.status_code == 422

    def test_invalid_num_step(self, client, auth_headers):
        resp = client.post(
            "/generate/auto",
            json={"text": "hello", "num_step": 0},
            headers=auth_headers,
        )
        assert resp.status_code == 422

    def test_invalid_guidance_scale(self, client, auth_headers):
        resp = client.post(
            "/generate/auto",
            json={"text": "hello", "guidance_scale": 99.0},
            headers=auth_headers,
        )
        assert resp.status_code == 422

    def test_custom_params(self, client, auth_headers):
        resp = client.post(
            "/generate/auto",
            json={
                "text": "hello",
                "num_step": 16,
                "guidance_scale": 1.5,
                "speed": 1.2,
                "t_shift": 0.2,
            },
            headers=auth_headers,
        )
        assert resp.status_code == 200


class TestGenerateDesign:
    def test_valid_request(self, client, auth_headers):
        resp = client.post(
            "/generate/design",
            json={
                "text": "Hello world",
                "instruct": "female, young adult, high pitch",
            },
            headers=auth_headers,
        )
        assert resp.status_code == 200
        assert resp.headers["content-type"] == "audio/wav"

    def test_empty_text_returns_422(self, client, auth_headers):
        resp = client.post(
            "/generate/design",
            json={"text": "", "instruct": "female"},
            headers=auth_headers,
        )
        assert resp.status_code == 422

    def test_instruct_too_long_returns_422(self, client, auth_headers):
        resp = client.post(
            "/generate/design",
            json={"text": "hello", "instruct": "a" * 501},
            headers=auth_headers,
        )
        assert resp.status_code == 422


class TestGenerateClone:
    def test_valid_request(self, client, auth_headers):
        wav_data = make_wav_bytes()
        resp = client.post(
            "/generate/clone",
            data={"text": "Hello world"},
            files={"ref_audio": ("ref.wav", wav_data, "audio/wav")},
            headers=auth_headers,
        )
        assert resp.status_code == 200
        assert resp.headers["content-type"] == "audio/wav"

    def test_with_ref_text(self, client, auth_headers):
        wav_data = make_wav_bytes()
        resp = client.post(
            "/generate/clone",
            data={
                "text": "Hello world",
                "ref_text": "This is the reference transcription",
            },
            files={"ref_audio": ("ref.wav", wav_data, "audio/wav")},
            headers=auth_headers,
        )
        assert resp.status_code == 200

    def test_missing_ref_audio_returns_422(self, client, auth_headers):
        resp = client.post(
            "/generate/clone",
            data={"text": "Hello world"},
            headers=auth_headers,
        )
        assert resp.status_code == 422

    def test_empty_text_returns_422(self, client, auth_headers):
        wav_data = make_wav_bytes()
        resp = client.post(
            "/generate/clone",
            data={"text": "   "},
            files={"ref_audio": ("ref.wav", wav_data, "audio/wav")},
            headers=auth_headers,
        )
        assert resp.status_code == 422

    def test_invalid_audio_returns_422(self, client, auth_headers):
        resp = client.post(
            "/generate/clone",
            data={"text": "Hello"},
            files={"ref_audio": ("ref.wav", b"not audio data", "audio/wav")},
            headers=auth_headers,
        )
        assert resp.status_code == 422

    def test_oversized_audio_returns_422(self, client, auth_headers):
        # 51 MB of zeros
        big_data = b"\x00" * (51 * 1024 * 1024)
        resp = client.post(
            "/generate/clone",
            data={"text": "Hello"},
            files={"ref_audio": ("ref.wav", big_data, "audio/wav")},
            headers=auth_headers,
        )
        assert resp.status_code == 422


class TestModelNotLoaded:
    def test_generate_when_model_not_loaded(self):
        """Test that generation returns 503 when model is not loaded."""
        with patch("server.model", None), \
             patch("server.model_loading", True), \
             patch("server.model_error", None):
            from server import app
            client = TestClient(app)
            resp = client.post(
                "/generate/auto",
                json={"text": "hello"},
                headers={"Authorization": "Bearer test-token-123"},
            )
            # Should get either 503 (model not loaded) or 500
            assert resp.status_code in (500, 503)


class TestValidation:
    def test_speed_below_range(self, client, auth_headers):
        resp = client.post(
            "/generate/auto",
            json={"text": "hello", "speed": 0.05},
            headers=auth_headers,
        )
        assert resp.status_code == 422

    def test_speed_above_range(self, client, auth_headers):
        resp = client.post(
            "/generate/auto",
            json={"text": "hello", "speed": 10.0},
            headers=auth_headers,
        )
        assert resp.status_code == 422

    def test_t_shift_out_of_range(self, client, auth_headers):
        resp = client.post(
            "/generate/auto",
            json={"text": "hello", "t_shift": 5.0},
            headers=auth_headers,
        )
        assert resp.status_code == 422
