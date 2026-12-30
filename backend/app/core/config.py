from pathlib import Path

from pydantic import field_validator
from pydantic_settings import BaseSettings, SettingsConfigDict


_ENV_FILE = Path(__file__).resolve().parents[2] / ".env"


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=_ENV_FILE,
        env_file_encoding="utf-8",
        extra="ignore",
    )

    app_name: str = "Economy Digital API"
    debug: bool = False
    supabase_url: str = ""
    supabase_publishable_key: str = ""
    supabase_service_role_key: str = ""
    gemini_api_key: str = ""
    gemini_model: str = "gemini-3.5-flash-lite"
    firebase_service_account_json: str = ""
    cors_origins: list[str] = [
        "http://localhost:5173",
        "http://127.0.0.1:5173",
    ]
    cors_origin_regex: str | None = r"^https?://(localhost|127\.0\.0\.1)(:\d+)?$"

    @field_validator(
        "app_name",
        "supabase_url",
        "supabase_publishable_key",
        "supabase_service_role_key",
        "gemini_api_key",
        "gemini_model",
        mode="before",
    )
    @classmethod
    def _clean_env_string(cls, value: object) -> object:
        if isinstance(value, str):
            return value.strip().strip('"').strip("'").strip()
        return value

    @field_validator("supabase_url", mode="after")
    @classmethod
    def _normalize_supabase_url(cls, value: str) -> str:
        url = value.rstrip("/")
        if url.endswith(".supabase.c"):
            url = url + "o"
        return url


settings = Settings()
