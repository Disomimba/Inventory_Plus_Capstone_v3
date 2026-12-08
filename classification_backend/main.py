"""Vercel ASGI entrypoint for the classification API."""

from app.api import create_app

app = create_app()
