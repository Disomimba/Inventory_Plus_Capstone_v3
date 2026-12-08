"""Run the classification service with ``python run_api.py``."""

import os

import uvicorn
from dotenv import load_dotenv

load_dotenv()


if __name__ == "__main__":
    uvicorn.run(
        "app.api:create_app",
        factory=True,
        host=os.getenv("CLASSIFICATION_API_HOST", "127.0.0.1"),
        port=int(os.getenv("CLASSIFICATION_API_PORT", "8000")),
    )
