"""Authenticated, read-only hardware classification API."""

from __future__ import annotations

import os
from threading import Lock

import httpx
from fastapi import FastAPI, Header, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field

from .classification import (
    GeminiConfigurationError,
    GeminiHardwareClassifier,
    GeminiRateLimitError,
    GeminiServiceError,
    GeminiTimeoutError,
    HardwareProductClassifier,
)


class ClassificationRequest(BaseModel):
    product_name: str = Field(min_length=1, max_length=200)
    category: str | None = Field(default=None, max_length=120)
    description: str | None = Field(default=None, max_length=1000)
    engine: str = Field(default="existing", pattern="^(existing|gemini)$")


def _session_token(authorization: str | None) -> str:
    if not authorization:
        raise HTTPException(status_code=401, detail="Bearer session token is required")
    scheme, separator, token = authorization.partition(" ")
    if separator != " " or scheme.casefold() != "bearer" or not token.strip():
        raise HTTPException(status_code=401, detail="Bearer session token is invalid")
    return token.strip()


def _require_admin(token: str, *, client: httpx.Client, url: str, key: str) -> None:
    try:
        response = client.post(
            f"{url.rstrip('/')}/rest/v1/rpc/profile_restore_session_v1",
            headers={
                "apikey": key,
                "Authorization": f"Bearer {key}",
                "Content-Type": "application/json",
            },
            json={"p_session_token": token},
        )
    except httpx.TimeoutException as error:
        raise HTTPException(status_code=504, detail="Authentication data source timed out") from error
    except httpx.NetworkError as error:
        raise HTTPException(status_code=503, detail="Authentication data source is unavailable") from error
    if response.status_code >= 400:
        raise HTTPException(status_code=401, detail="Session is invalid or expired")
    try:
        payload = response.json()
        profile = payload["profile"]
        if not isinstance(profile, dict):
            raise TypeError("Invalid profile")
        role = str(profile["role"]).casefold()
        if not profile.get("id") or not profile.get("location_id"):
            raise ValueError("Incomplete profile")
    except (ValueError, KeyError, TypeError):
        raise HTTPException(status_code=401, detail="Session is invalid or expired") from None
    if role != "admin":
        raise HTTPException(status_code=403, detail="Hardware classification is available to Admin users only")


def create_app(
    *,
    classifier: HardwareProductClassifier | None = None,
    gemini_classifier: GeminiHardwareClassifier | None = None,
    auth_client: httpx.Client | None = None,
    supabase_url: str | None = None,
    supabase_publishable_key: str | None = None,
) -> FastAPI:
    url = supabase_url or os.getenv("SUPABASE_URL", "").strip()
    key = supabase_publishable_key or os.getenv("SUPABASE_PUBLISHABLE_KEY", "").strip()
    if not url or not key:
        raise RuntimeError("SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY are required")

    app = FastAPI(title="Inventory Plus Classification API")
    origins = tuple(
        value.strip() for value in os.getenv("CLASSIFICATION_CORS_ORIGINS", "").split(",")
        if value.strip()
    )
    if origins:
        app.add_middleware(
            CORSMiddleware,
            allow_origins=list(origins),
            allow_methods=["POST", "OPTIONS"],
            allow_headers=["Authorization", "Content-Type", "Accept"],
        )
    knowledge_classifier = classifier or HardwareProductClassifier.load_default()
    selected_gemini = gemini_classifier
    gemini_lock = Lock()
    client = auth_client or httpx.Client(timeout=10)

    @app.post("/v1/classification")
    def classify_product(
        request: ClassificationRequest,
        authorization: str | None = Header(default=None),
    ) -> dict[str, object]:
        nonlocal selected_gemini
        token = _session_token(authorization)
        _require_admin(token, client=client, url=url, key=key)
        try:
            if request.engine == "gemini":
                if selected_gemini is None:
                    with gemini_lock:
                        if selected_gemini is None:
                            selected_gemini = GeminiHardwareClassifier.from_environment(
                                knowledge_classifier=knowledge_classifier
                            )
                active_classifier = selected_gemini
            else:
                active_classifier = knowledge_classifier
            result = active_classifier.classify(
                product_name=request.product_name,
                category=request.category,
                description=request.description,
            )
            return {
                "schema_version": "classification-v3",
                "classifier_version": active_classifier.version,
                "engine": request.engine,
                "read_only": True,
                "result": result.to_dict(),
            }
        except GeminiConfigurationError as error:
            raise HTTPException(status_code=503, detail=str(error)) from error
        except GeminiRateLimitError as error:
            raise HTTPException(status_code=429, detail=str(error)) from error
        except GeminiTimeoutError as error:
            raise HTTPException(status_code=504, detail=str(error)) from error
        except GeminiServiceError as error:
            raise HTTPException(status_code=503, detail=str(error)) from error

    return app
