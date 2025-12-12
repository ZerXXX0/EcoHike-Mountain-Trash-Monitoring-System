"""
Image Service

Handles image storage, thumbnails, and base64 encoding/decoding.
"""

import base64
import os
from pathlib import Path
from typing import Optional
from uuid import uuid4

from PIL import Image

from ..config import settings


class ImageService:
    """Service for handling image storage and processing."""
    
    @staticmethod
    def save_image_from_base64(
        base64_data: str,
        detection_id: str,
    ) -> Optional[str]:
        """
        Save a base64 encoded image to disk.
        
        Returns the relative path to the saved image.
        """
        if not base64_data:
            return None
        
        try:
            # Decode base64
            if "," in base64_data:
                # Handle data URL format
                base64_data = base64_data.split(",")[1]
            
            image_data = base64.b64decode(base64_data)
            
            # Generate filename
            filename = f"{detection_id}.jpg"
            filepath = settings.upload_path / filename
            
            # Save image
            with open(filepath, "wb") as f:
                f.write(image_data)
            
            return filename
            
        except Exception as e:
            print(f"Error saving image: {e}")
            return None
    
    @staticmethod
    def save_thumbnail_from_base64(
        base64_data: str,
        detection_id: str,
    ) -> Optional[str]:
        """
        Save a base64 encoded thumbnail to disk.
        
        Returns the relative path to the saved thumbnail.
        """
        if not base64_data:
            return None
        
        try:
            # Decode base64
            if "," in base64_data:
                base64_data = base64_data.split(",")[1]
            
            image_data = base64.b64decode(base64_data)
            
            # Generate filename
            filename = f"{detection_id}_thumb.jpg"
            filepath = settings.thumbnails_path / filename
            
            # Save thumbnail
            with open(filepath, "wb") as f:
                f.write(image_data)
            
            return f"thumbnails/{filename}"
            
        except Exception as e:
            print(f"Error saving thumbnail: {e}")
            return None
    
    @staticmethod
    def generate_thumbnail(
        image_path: str,
        detection_id: str,
    ) -> Optional[str]:
        """
        Generate a thumbnail from an existing image.
        
        Returns the relative path to the saved thumbnail.
        """
        try:
            full_path = settings.upload_path / image_path
            
            if not full_path.exists():
                return None
            
            # Open and resize
            with Image.open(full_path) as img:
                img.thumbnail(settings.thumbnail_size, Image.Resampling.LANCZOS)
                
                # Save thumbnail
                filename = f"{detection_id}_thumb.jpg"
                thumb_path = settings.thumbnails_path / filename
                
                img.save(thumb_path, "JPEG", quality=85)
                
                return f"thumbnails/{filename}"
                
        except Exception as e:
            print(f"Error generating thumbnail: {e}")
            return None
    
    @staticmethod
    def delete_images(detection_id: str) -> None:
        """Delete all images associated with a detection."""
        
        try:
            # Delete main image
            image_path = settings.upload_path / f"{detection_id}.jpg"
            if image_path.exists():
                os.remove(image_path)
            
            # Delete thumbnail
            thumb_path = settings.thumbnails_path / f"{detection_id}_thumb.jpg"
            if thumb_path.exists():
                os.remove(thumb_path)
                
        except Exception as e:
            print(f"Error deleting images: {e}")
    
    @staticmethod
    def get_image_url(image_path: Optional[str], base_url: str) -> Optional[str]:
        """Get full URL for an image."""
        if not image_path:
            return None
        return f"{base_url}/uploads/{image_path}"
    
    @staticmethod
    def get_thumbnail_url(thumbnail_path: Optional[str], base_url: str) -> Optional[str]:
        """Get full URL for a thumbnail."""
        if not thumbnail_path:
            return None
        return f"{base_url}/uploads/{thumbnail_path}"
