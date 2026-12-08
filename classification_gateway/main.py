"""Public same-origin route for the private classification service."""

from __future__ import annotations

import os

import httpx
from fastapi import FastAPI, HTTPException, Request
from fastapi.responses import Response


app = FastAPI(title="Inventory Plus Classification Gateway")


@app.post("/v1/classification")
async def classify(request: Request) -> Response:
    # Vercel injects this binding into the function at runtime.
    backend_url = os.getenv("CLASSIFICATION_BACKEND_URL", "").strip()
    if not backend_url:
        raise HTTPException(status_code=503, detail="Classification service is unavailable")

    try:
        async with httpx.AsyncClient(timeout=25) as client:
            upstream = await client.post(
                f"{backend_url.rstrip('/')}/v1/classification",
                content=await request.body(),
                headers={
                    "Authorization": request.headers.get("Authorization", ""),
                    "Content-Type": "application/json",
                    "Accept": "application/json",
                },
            )
    except httpx.TimeoutException as error:
        raise HTTPException(status_code=504, detail="Classification service timed out") from error
    except httpx.NetworkError as error:
        raise HTTPException(status_code=503, detail="Classification service is unavailable") from error

    return Response(
        content=upstream.content,
        status_code=upstream.status_code,
        headers={"Content-Type": upstream.headers.get("Content-Type", "application/json")},
    )
