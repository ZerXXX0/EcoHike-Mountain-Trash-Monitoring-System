"""
Postprocessing Utilities

Mobile-compatible postprocessing functions for YOLO TFLite output.
These functions mirror the Dart implementation for consistency.
"""

import numpy as np
from typing import List, Tuple, NamedTuple


class Detection(NamedTuple):
    """Detection result."""
    x: float
    y: float
    width: float
    height: float
    class_id: int
    class_name: str
    confidence: float


class BoundingBox(NamedTuple):
    """Bounding box in corner format."""
    x1: float
    y1: float
    x2: float
    y2: float
    class_id: int
    confidence: float


def decode_yolo_output(
    output: np.ndarray,
    num_classes: int = 9,
    conf_threshold: float = 0.25,
) -> List[BoundingBox]:
    """
    Decode raw YOLO output to bounding boxes.
    
    Args:
        output: Raw model output, shape varies by export format
        num_classes: Number of detection classes
        conf_threshold: Minimum confidence threshold
    
    Returns:
        List of BoundingBox objects
    """
    # Remove batch dimension if present
    if len(output.shape) == 3:
        output = output[0]
    
    # Transpose if needed (some exports are [features, detections])
    if output.shape[0] < output.shape[1]:
        output = output.T
    
    boxes = []
    
    for det in output:
        if len(det) >= 4 + num_classes:
            x, y, w, h = det[:4]
            
            # Check if there's an objectness score
            if len(det) == 5 + num_classes:
                obj_conf = det[4]
                class_scores = det[5:]
            else:
                obj_conf = 1.0
                class_scores = det[4:]
            
            # Apply sigmoid if values are logits
            if np.any(class_scores < 0) or np.any(class_scores > 1):
                class_scores = 1 / (1 + np.exp(-class_scores))
            
            class_id = np.argmax(class_scores)
            class_conf = class_scores[class_id]
            confidence = obj_conf * class_conf
            
            if confidence >= conf_threshold:
                # Convert to corner format
                x1 = x - w / 2
                y1 = y - h / 2
                x2 = x + w / 2
                y2 = y + h / 2
                
                boxes.append(BoundingBox(
                    x1=float(x1),
                    y1=float(y1),
                    x2=float(x2),
                    y2=float(y2),
                    class_id=int(class_id),
                    confidence=float(confidence),
                ))
    
    return boxes


def perform_nms(
    boxes: List[BoundingBox],
    iou_threshold: float = 0.45,
) -> List[BoundingBox]:
    """
    Apply Non-Maximum Suppression.
    
    Args:
        boxes: List of bounding boxes
        iou_threshold: IoU threshold for suppression
    
    Returns:
        Filtered list of bounding boxes
    """
    if not boxes:
        return []
    
    # Sort by confidence (descending)
    boxes = sorted(boxes, key=lambda x: x.confidence, reverse=True)
    
    keep = []
    
    while boxes:
        best = boxes.pop(0)
        keep.append(best)
        
        # Filter remaining boxes
        boxes = [
            box for box in boxes
            if calculate_iou(best, box) < iou_threshold or box.class_id != best.class_id
        ]
    
    return keep


def perform_class_aware_nms(
    boxes: List[BoundingBox],
    iou_threshold: float = 0.45,
) -> List[BoundingBox]:
    """
    Apply class-aware Non-Maximum Suppression.
    NMS is applied separately per class.
    
    Args:
        boxes: List of bounding boxes
        iou_threshold: IoU threshold for suppression
    
    Returns:
        Filtered list of bounding boxes
    """
    if not boxes:
        return []
    
    # Group by class
    class_boxes = {}
    for box in boxes:
        if box.class_id not in class_boxes:
            class_boxes[box.class_id] = []
        class_boxes[box.class_id].append(box)
    
    # Apply NMS per class
    keep = []
    for class_id, class_group in class_boxes.items():
        class_group = sorted(class_group, key=lambda x: x.confidence, reverse=True)
        
        while class_group:
            best = class_group.pop(0)
            keep.append(best)
            
            class_group = [
                box for box in class_group
                if calculate_iou(best, box) < iou_threshold
            ]
    
    return keep


def calculate_iou(box1: BoundingBox, box2: BoundingBox) -> float:
    """Calculate Intersection over Union between two boxes."""
    # Intersection
    xi1 = max(box1.x1, box2.x1)
    yi1 = max(box1.y1, box2.y1)
    xi2 = min(box1.x2, box2.x2)
    yi2 = min(box1.y2, box2.y2)
    
    inter_width = max(0, xi2 - xi1)
    inter_height = max(0, yi2 - yi1)
    inter_area = inter_width * inter_height
    
    # Union
    area1 = (box1.x2 - box1.x1) * (box1.y2 - box1.y1)
    area2 = (box2.x2 - box2.x1) * (box2.y2 - box2.y1)
    union_area = area1 + area2 - inter_area
    
    if union_area <= 0:
        return 0.0
    
    return inter_area / union_area


def scale_boxes(
    boxes: List[BoundingBox],
    original_shape: Tuple[int, int],
    input_size: int,
    pad: Tuple[int, int] = (0, 0),
) -> List[BoundingBox]:
    """
    Scale boxes from model input size to original image size.
    
    Args:
        boxes: List of bounding boxes (normalized 0-1)
        original_shape: Original image (height, width)
        input_size: Model input size
        pad: Letterbox padding (pad_x, pad_y)
    
    Returns:
        Scaled bounding boxes
    """
    orig_h, orig_w = original_shape
    pad_x, pad_y = pad
    
    # Calculate scale
    scale = min(input_size / orig_h, input_size / orig_w)
    
    scaled_boxes = []
    for box in boxes:
        # Remove padding and scale
        x1 = (box.x1 * input_size - pad_x) / scale
        y1 = (box.y1 * input_size - pad_y) / scale
        x2 = (box.x2 * input_size - pad_x) / scale
        y2 = (box.y2 * input_size - pad_y) / scale
        
        # Clip to image bounds
        x1 = max(0, min(x1, orig_w))
        y1 = max(0, min(y1, orig_h))
        x2 = max(0, min(x2, orig_w))
        y2 = max(0, min(y2, orig_h))
        
        scaled_boxes.append(BoundingBox(
            x1=x1, y1=y1, x2=x2, y2=y2,
            class_id=box.class_id,
            confidence=box.confidence,
        ))
    
    return scaled_boxes


def boxes_to_detections(
    boxes: List[BoundingBox],
    class_names: List[str],
) -> List[Detection]:
    """
    Convert bounding boxes to Detection objects.
    
    Args:
        boxes: List of bounding boxes
        class_names: List of class names
    
    Returns:
        List of Detection objects
    """
    detections = []
    for box in boxes:
        # Convert to center format
        width = box.x2 - box.x1
        height = box.y2 - box.y1
        x = box.x1 + width / 2
        y = box.y1 + height / 2
        
        class_name = class_names[box.class_id] if box.class_id < len(class_names) else f"class_{box.class_id}"
        
        detections.append(Detection(
            x=x,
            y=y,
            width=width,
            height=height,
            class_id=box.class_id,
            class_name=class_name,
            confidence=box.confidence,
        ))
    
    return detections


def full_postprocess(
    output: np.ndarray,
    class_names: List[str],
    conf_threshold: float = 0.25,
    iou_threshold: float = 0.45,
    original_shape: Tuple[int, int] = None,
    input_size: int = 640,
    pad: Tuple[int, int] = (0, 0),
) -> List[Detection]:
    """
    Full postprocessing pipeline.
    
    Args:
        output: Raw model output
        class_names: List of class names
        conf_threshold: Confidence threshold
        iou_threshold: NMS IoU threshold
        original_shape: Original image shape (height, width)
        input_size: Model input size
        pad: Letterbox padding
    
    Returns:
        List of Detection objects
    """
    # Decode output
    boxes = decode_yolo_output(output, len(class_names), conf_threshold)
    
    # Apply NMS
    boxes = perform_class_aware_nms(boxes, iou_threshold)
    
    # Scale to original size if needed
    if original_shape:
        boxes = scale_boxes(boxes, original_shape, input_size, pad)
    
    # Convert to detections
    detections = boxes_to_detections(boxes, class_names)
    
    return detections
