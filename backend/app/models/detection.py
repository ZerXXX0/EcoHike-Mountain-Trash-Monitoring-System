"""
Detection Model

SQLAlchemy model for detection records synced from mobile devices.
"""

from datetime import datetime
from typing import Optional
from uuid import uuid4

from sqlalchemy import (
    Column,
    DateTime,
    Float,
    ForeignKey,
    Integer,
    String,
    Text,
    func,
)
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import relationship, Mapped, mapped_column

from ..database import Base


class Detection(Base):
    """Detection record from mobile app."""
    
    __tablename__ = "detections"
    
    # Primary key - uses UUID from mobile app
    id: Mapped[str] = mapped_column(String(36), primary_key=True)
    
    # Timestamps
    created_at: Mapped[datetime] = mapped_column(
        DateTime,
        default=datetime.utcnow,
        nullable=False,
    )
    synced_at: Mapped[datetime] = mapped_column(
        DateTime,
        default=datetime.utcnow,
        server_default=func.now(),
        nullable=False,
    )
    device_created_at: Mapped[Optional[datetime]] = mapped_column(
        DateTime,
        nullable=True,
    )
    
    # Location
    latitude: Mapped[Optional[float]] = mapped_column(Float, nullable=True)
    longitude: Mapped[Optional[float]] = mapped_column(Float, nullable=True)
    altitude: Mapped[Optional[float]] = mapped_column(Float, nullable=True)
    accuracy: Mapped[Optional[float]] = mapped_column(Float, nullable=True)
    
    # Image paths
    image_path: Mapped[Optional[str]] = mapped_column(String(255), nullable=True)
    thumbnail_path: Mapped[Optional[str]] = mapped_column(String(255), nullable=True)
    
    # Device info
    device_id: Mapped[Optional[str]] = mapped_column(String(100), nullable=True)
    
    # Relationships
    bounding_boxes: Mapped[list["BoundingBox"]] = relationship(
        "BoundingBox",
        back_populates="detection",
        cascade="all, delete-orphan",
        lazy="selectin",
    )
    
    @property
    def detection_count(self) -> int:
        """Get number of detections in this record."""
        return len(self.bounding_boxes)
    
    @property
    def has_location(self) -> bool:
        """Check if this detection has GPS location."""
        return self.latitude is not None and self.longitude is not None
    
    def __repr__(self) -> str:
        return f"<Detection(id={self.id}, count={self.detection_count})>"


class BoundingBox(Base):
    """Individual bounding box within a detection."""
    
    __tablename__ = "bounding_boxes"
    
    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    detection_id: Mapped[str] = mapped_column(
        String(36),
        ForeignKey("detections.id", ondelete="CASCADE"),
        nullable=False,
    )
    
    # Bounding box coordinates (normalized 0-1)
    x: Mapped[float] = mapped_column(Float, nullable=False)
    y: Mapped[float] = mapped_column(Float, nullable=False)
    width: Mapped[float] = mapped_column(Float, nullable=False)
    height: Mapped[float] = mapped_column(Float, nullable=False)
    
    # Classification
    class_id: Mapped[int] = mapped_column(Integer, nullable=False)
    class_name: Mapped[str] = mapped_column(String(50), nullable=False)
    confidence: Mapped[float] = mapped_column(Float, nullable=False)
    
    # Relationship
    detection: Mapped["Detection"] = relationship(
        "Detection",
        back_populates="bounding_boxes",
    )
    
    def __repr__(self) -> str:
        return f"<BoundingBox(class={self.class_name}, conf={self.confidence:.2f})>"
