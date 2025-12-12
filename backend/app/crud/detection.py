"""
Detection CRUD Operations

Database operations for detection records.
"""

from collections import defaultdict
from datetime import datetime, timedelta
from typing import Optional, Sequence

from sqlalchemy import delete, func, select, and_
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from ..models.detection import Detection, BoundingBox
from ..schemas.detection import (
    DetectionCreate,
    DetectionFilter,
    HeatmapPoint,
)
from ..config import settings


async def create_detection(
    db: AsyncSession,
    detection_data: DetectionCreate,
    image_path: Optional[str] = None,
    thumbnail_path: Optional[str] = None,
) -> Detection:
    """Create a new detection record with bounding boxes."""
    
    # Check if detection already exists (idempotent sync)
    existing = await get_detection(db, detection_data.id)
    if existing:
        return existing
    
    # Create detection record
    detection = Detection(
        id=detection_data.id,
        device_created_at=detection_data.created_at,
        latitude=detection_data.latitude,
        longitude=detection_data.longitude,
        altitude=detection_data.altitude,
        accuracy=detection_data.accuracy,
        image_path=image_path,
        thumbnail_path=thumbnail_path,
        device_id=detection_data.device_id,
    )
    
    # Add bounding boxes
    for bbox_data in detection_data.bounding_boxes:
        bbox = BoundingBox(
            x=bbox_data.x,
            y=bbox_data.y,
            width=bbox_data.width,
            height=bbox_data.height,
            class_id=bbox_data.class_id,
            class_name=bbox_data.class_name,
            confidence=bbox_data.confidence,
        )
        detection.bounding_boxes.append(bbox)
    
    db.add(detection)
    await db.flush()
    await db.refresh(detection)
    
    return detection


async def get_detection(
    db: AsyncSession,
    detection_id: str,
) -> Optional[Detection]:
    """Get a single detection by ID."""
    
    result = await db.execute(
        select(Detection)
        .options(selectinload(Detection.bounding_boxes))
        .where(Detection.id == detection_id)
    )
    return result.scalar_one_or_none()


async def get_detections(
    db: AsyncSession,
    filter_params: DetectionFilter,
) -> tuple[Sequence[Detection], int]:
    """Get paginated list of detections with filters."""
    
    # Base query
    query = select(Detection).options(selectinload(Detection.bounding_boxes))
    count_query = select(func.count(Detection.id))
    
    # Apply filters
    conditions = []
    
    if filter_params.start_date:
        conditions.append(Detection.device_created_at >= filter_params.start_date)
    
    if filter_params.end_date:
        conditions.append(Detection.device_created_at <= filter_params.end_date)
    
    if filter_params.has_location is True:
        conditions.append(Detection.latitude.isnot(None))
        conditions.append(Detection.longitude.isnot(None))
    elif filter_params.has_location is False:
        conditions.append(
            (Detection.latitude.is_(None)) | (Detection.longitude.is_(None))
        )
    
    if filter_params.device_id:
        conditions.append(Detection.device_id == filter_params.device_id)
    
    # Filter by class IDs (requires join with bounding boxes)
    if filter_params.class_ids:
        subquery = (
            select(BoundingBox.detection_id)
            .where(BoundingBox.class_id.in_(filter_params.class_ids))
            .distinct()
        )
        conditions.append(Detection.id.in_(subquery))
    
    # Filter by min confidence
    if filter_params.min_confidence:
        subquery = (
            select(BoundingBox.detection_id)
            .where(BoundingBox.confidence >= filter_params.min_confidence)
            .distinct()
        )
        conditions.append(Detection.id.in_(subquery))
    
    if conditions:
        query = query.where(and_(*conditions))
        count_query = count_query.where(and_(*conditions))
    
    # Get total count
    total_result = await db.execute(count_query)
    total = total_result.scalar() or 0
    
    # Apply pagination
    offset = (filter_params.page - 1) * filter_params.page_size
    query = (
        query
        .order_by(Detection.device_created_at.desc())
        .offset(offset)
        .limit(filter_params.page_size)
    )
    
    result = await db.execute(query)
    detections = result.scalars().all()
    
    return detections, total


async def delete_detection(
    db: AsyncSession,
    detection_id: str,
) -> bool:
    """Delete a detection by ID."""
    
    result = await db.execute(
        delete(Detection).where(Detection.id == detection_id)
    )
    return result.rowcount > 0


async def get_detection_count(db: AsyncSession) -> int:
    """Get total number of detections."""
    
    result = await db.execute(select(func.count(Detection.id)))
    return result.scalar() or 0


async def get_heatmap_data(
    db: AsyncSession,
    precision: int = 3,
    start_date: Optional[datetime] = None,
    end_date: Optional[datetime] = None,
) -> list[HeatmapPoint]:
    """
    Get heatmap data aggregated by location.
    
    Args:
        precision: Decimal precision for grouping (3 = ~100m, 4 = ~10m)
    """
    
    # Build query to get all detections with location
    query = (
        select(Detection)
        .options(selectinload(Detection.bounding_boxes))
        .where(Detection.latitude.isnot(None))
        .where(Detection.longitude.isnot(None))
    )
    
    if start_date:
        query = query.where(Detection.device_created_at >= start_date)
    if end_date:
        query = query.where(Detection.device_created_at <= end_date)
    
    result = await db.execute(query)
    detections = result.scalars().all()
    
    # Aggregate by rounded location
    location_data: dict[tuple[float, float], dict] = defaultdict(
        lambda: {"count": 0, "classes": defaultdict(int)}
    )
    
    for detection in detections:
        # Round coordinates to specified precision
        lat = round(detection.latitude, precision)
        lng = round(detection.longitude, precision)
        key = (lat, lng)
        
        location_data[key]["count"] += len(detection.bounding_boxes)
        
        for bbox in detection.bounding_boxes:
            location_data[key]["classes"][bbox.class_name] += 1
    
    # Convert to response format
    points = [
        HeatmapPoint(
            latitude=lat,
            longitude=lng,
            count=data["count"],
            class_breakdown=dict(data["classes"]),
        )
        for (lat, lng), data in location_data.items()
    ]
    
    return points


async def get_stats(db: AsyncSession) -> dict:
    """Get detection statistics."""
    
    now = datetime.utcnow()
    today_start = now.replace(hour=0, minute=0, second=0, microsecond=0)
    week_start = today_start - timedelta(days=now.weekday())
    month_start = now.replace(day=1, hour=0, minute=0, second=0, microsecond=0)
    
    # Total detections
    total_result = await db.execute(select(func.count(Detection.id)))
    total_detections = total_result.scalar() or 0
    
    # Total items (bounding boxes)
    items_result = await db.execute(select(func.count(BoundingBox.id)))
    total_items = items_result.scalar() or 0
    
    # Today
    today_result = await db.execute(
        select(func.count(Detection.id))
        .where(Detection.device_created_at >= today_start)
    )
    detections_today = today_result.scalar() or 0
    
    # This week
    week_result = await db.execute(
        select(func.count(Detection.id))
        .where(Detection.device_created_at >= week_start)
    )
    detections_this_week = week_result.scalar() or 0
    
    # This month
    month_result = await db.execute(
        select(func.count(Detection.id))
        .where(Detection.device_created_at >= month_start)
    )
    detections_this_month = month_result.scalar() or 0
    
    # Class breakdown
    class_breakdown = await get_class_breakdown(db)
    
    # Recent activity (last 7 days by day)
    recent_activity = []
    for i in range(7):
        day_start = today_start - timedelta(days=i)
        day_end = day_start + timedelta(days=1)
        
        day_result = await db.execute(
            select(func.count(Detection.id))
            .where(Detection.device_created_at >= day_start)
            .where(Detection.device_created_at < day_end)
        )
        count = day_result.scalar() or 0
        
        recent_activity.append({
            "date": day_start.isoformat(),
            "count": count,
        })
    
    return {
        "total_detections": total_detections,
        "total_items": total_items,
        "detections_today": detections_today,
        "detections_this_week": detections_this_week,
        "detections_this_month": detections_this_month,
        "class_breakdown": class_breakdown,
        "recent_activity": recent_activity,
    }


async def get_class_breakdown(db: AsyncSession) -> dict[str, int]:
    """Get count of detections by class."""
    
    result = await db.execute(
        select(BoundingBox.class_name, func.count(BoundingBox.id))
        .group_by(BoundingBox.class_name)
    )
    
    return {row[0]: row[1] for row in result.all()}
