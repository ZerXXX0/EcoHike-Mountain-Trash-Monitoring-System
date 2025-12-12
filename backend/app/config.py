"""
Mountain Trash Monitor - Backend Configuration

Application settings loaded from environment variables.
"""

from functools import lru_cache
from pathlib import Path
from typing import Optional

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """Application settings."""
    
    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        case_sensitive=False,
    )
    
    # App info
    app_name: str = "Mountain Trash Monitor API"
    app_version: str = "1.0.0"
    debug: bool = False
    
    # Server
    host: str = "0.0.0.0"
    port: int = 8000
    
    # Database
    database_url: str = "sqlite+aiosqlite:///./data/app.db"
    
    # Security
    secret_key: str = "changeme-in-production"
    api_key: Optional[str] = None
    algorithm: str = "HS256"
    access_token_expire_minutes: int = 1440  # 24 hours
    
    # File uploads
    upload_dir: str = "./uploads"
    max_upload_size: int = 10 * 1024 * 1024  # 10MB
    thumbnail_size: tuple[int, int] = (256, 256)
    
    # Trash classes (must match mobile app)
    trash_classes: list[str] = [
        "plastic_bottle",
        "can",
        "paper",
        "plastic_bag",
        "wrapper",
        "cigarette",
        "glass",
        "organic",
        "other"
    ]
    
    @property
    def upload_path(self) -> Path:
        """Get upload directory as Path object."""
        path = Path(self.upload_dir)
        path.mkdir(parents=True, exist_ok=True)
        return path
    
    @property
    def thumbnails_path(self) -> Path:
        """Get thumbnails directory as Path object."""
        path = self.upload_path / "thumbnails"
        path.mkdir(parents=True, exist_ok=True)
        return path
    
    @property
    def is_sqlite(self) -> bool:
        """Check if using SQLite database."""
        return "sqlite" in self.database_url.lower()


@lru_cache()
def get_settings() -> Settings:
    """Get cached settings instance."""
    return Settings()


settings = get_settings()
