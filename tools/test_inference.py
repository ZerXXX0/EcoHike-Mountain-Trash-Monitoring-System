"""
TFLite Inference Test Script

Tests the converted TFLite model with sample images.

Usage:
    python test_inference.py --model yolov12.tflite --image test.jpg
"""

import argparse
import os
import time
from pathlib import Path

import cv2
import numpy as np


# Default trash classes (must match mobile app)
DEFAULT_CLASSES = [
    "plastic_bottle",
    "can",
    "paper",
    "plastic_bag",
    "wrapper",
    "cigarette",
    "glass",
    "organic",
    "other",
]


def load_tflite_model(model_path: str):
    """Load TFLite model and create interpreter."""
    try:
        import tensorflow as tf
        interpreter = tf.lite.Interpreter(model_path=model_path)
    except ImportError:
        import tflite_runtime.interpreter as tflite
        interpreter = tflite.Interpreter(model_path=model_path)
    
    interpreter.allocate_tensors()
    
    input_details = interpreter.get_input_details()
    output_details = interpreter.get_output_details()
    
    print(f"Model loaded: {model_path}")
    print(f"Input shape: {input_details[0]['shape']}")
    print(f"Input dtype: {input_details[0]['dtype']}")
    print(f"Output shape: {output_details[0]['shape']}")
    print(f"Output dtype: {output_details[0]['dtype']}")
    
    return interpreter, input_details, output_details


def preprocess_image(image_path: str, input_size: int = 640):
    """Preprocess image for inference."""
    # Load image
    img = cv2.imread(image_path)
    original_shape = img.shape[:2]  # (height, width)
    
    # Convert BGR to RGB
    img = cv2.cvtColor(img, cv2.COLOR_BGR2RGB)
    
    # Resize with letterbox
    img_resized, scale, pad = letterbox(img, input_size)
    
    # Normalize to 0-1
    img_normalized = img_resized.astype(np.float32) / 255.0
    
    # Add batch dimension
    img_batch = np.expand_dims(img_normalized, axis=0)
    
    return img_batch, original_shape, scale, pad


def letterbox(img: np.ndarray, new_size: int):
    """Resize image with letterbox padding."""
    h, w = img.shape[:2]
    scale = min(new_size / h, new_size / w)
    
    new_h, new_w = int(h * scale), int(w * scale)
    img_resized = cv2.resize(img, (new_w, new_h))
    
    # Create letterbox
    canvas = np.full((new_size, new_size, 3), 114, dtype=np.uint8)
    
    pad_h = (new_size - new_h) // 2
    pad_w = (new_size - new_w) // 2
    
    canvas[pad_h:pad_h + new_h, pad_w:pad_w + new_w] = img_resized
    
    return canvas, scale, (pad_w, pad_h)


def postprocess_detections(
    output: np.ndarray,
    conf_threshold: float = 0.25,
    iou_threshold: float = 0.45,
    num_classes: int = 9,
):
    """Postprocess YOLO output to get detections."""
    # Output shape: [1, num_detections, 5 + num_classes]
    # or [1, 5 + num_classes, num_detections] depending on export
    
    if len(output.shape) == 3:
        output = output[0]  # Remove batch dimension
    
    # Transpose if needed (YOLO exports vary)
    if output.shape[0] < output.shape[1]:
        output = output.T
    
    detections = []
    
    for detection in output:
        # Extract box and scores
        if len(detection) == 5 + num_classes:
            # Format: [x, y, w, h, obj_conf, class_scores...]
            x, y, w, h = detection[:4]
            obj_conf = detection[4]
            class_scores = detection[5:]
        else:
            # Format: [x, y, w, h, class_scores...] (no obj_conf)
            x, y, w, h = detection[:4]
            obj_conf = 1.0
            class_scores = detection[4:]
        
        # Get best class
        class_id = np.argmax(class_scores)
        class_conf = class_scores[class_id]
        
        # Combined confidence
        confidence = obj_conf * class_conf
        
        if confidence >= conf_threshold:
            detections.append({
                "x": float(x),
                "y": float(y),
                "w": float(w),
                "h": float(h),
                "confidence": float(confidence),
                "class_id": int(class_id),
            })
    
    # Apply NMS
    if detections:
        detections = apply_nms(detections, iou_threshold)
    
    return detections


def apply_nms(detections: list, iou_threshold: float = 0.45):
    """Apply Non-Maximum Suppression."""
    if not detections:
        return []
    
    # Sort by confidence
    detections = sorted(detections, key=lambda x: x["confidence"], reverse=True)
    
    keep = []
    while detections:
        best = detections.pop(0)
        keep.append(best)
        
        detections = [
            d for d in detections
            if calculate_iou(best, d) < iou_threshold or d["class_id"] != best["class_id"]
        ]
    
    return keep


def calculate_iou(box1: dict, box2: dict) -> float:
    """Calculate IoU between two boxes."""
    # Convert center format to corner format
    x1_1, y1_1 = box1["x"] - box1["w"] / 2, box1["y"] - box1["h"] / 2
    x2_1, y2_1 = box1["x"] + box1["w"] / 2, box1["y"] + box1["h"] / 2
    
    x1_2, y1_2 = box2["x"] - box2["w"] / 2, box2["y"] - box2["h"] / 2
    x2_2, y2_2 = box2["x"] + box2["w"] / 2, box2["y"] + box2["h"] / 2
    
    # Intersection
    xi1 = max(x1_1, x1_2)
    yi1 = max(y1_1, y1_2)
    xi2 = min(x2_1, x2_2)
    yi2 = min(y2_1, y2_2)
    
    inter_width = max(0, xi2 - xi1)
    inter_height = max(0, yi2 - yi1)
    inter_area = inter_width * inter_height
    
    # Union
    area1 = box1["w"] * box1["h"]
    area2 = box2["w"] * box2["h"]
    union_area = area1 + area2 - inter_area
    
    if union_area == 0:
        return 0
    
    return inter_area / union_area


def run_inference(
    interpreter,
    input_details,
    output_details,
    input_data: np.ndarray,
):
    """Run inference on the TFLite model."""
    # Check if INT8 quantized
    if input_details[0]['dtype'] == np.int8:
        input_scale = input_details[0]['quantization'][0]
        input_zero_point = input_details[0]['quantization'][1]
        input_data = (input_data / input_scale + input_zero_point).astype(np.int8)
    
    # Set input
    interpreter.set_tensor(input_details[0]['index'], input_data)
    
    # Run inference
    start_time = time.perf_counter()
    interpreter.invoke()
    inference_time = (time.perf_counter() - start_time) * 1000
    
    # Get output
    output_data = interpreter.get_tensor(output_details[0]['index'])
    
    # Dequantize if INT8
    if output_details[0]['dtype'] == np.int8:
        output_scale = output_details[0]['quantization'][0]
        output_zero_point = output_details[0]['quantization'][1]
        output_data = (output_data.astype(np.float32) - output_zero_point) * output_scale
    
    return output_data, inference_time


def draw_detections(
    image_path: str,
    detections: list,
    classes: list,
    output_path: str = None,
):
    """Draw detection boxes on image."""
    img = cv2.imread(image_path)
    h, w = img.shape[:2]
    
    colors = [
        (255, 0, 0), (0, 255, 0), (0, 0, 255), (255, 255, 0),
        (255, 0, 255), (0, 255, 255), (128, 0, 128), (0, 128, 0), (128, 128, 0)
    ]
    
    for det in detections:
        # Convert normalized coords to pixel coords
        x, y, bw, bh = det["x"], det["y"], det["w"], det["h"]
        
        x1 = int((x - bw / 2) * w)
        y1 = int((y - bh / 2) * h)
        x2 = int((x + bw / 2) * w)
        y2 = int((y + bh / 2) * h)
        
        class_id = det["class_id"]
        class_name = classes[class_id] if class_id < len(classes) else f"class_{class_id}"
        confidence = det["confidence"]
        color = colors[class_id % len(colors)]
        
        # Draw box
        cv2.rectangle(img, (x1, y1), (x2, y2), color, 2)
        
        # Draw label
        label = f"{class_name}: {confidence:.2f}"
        (label_w, label_h), _ = cv2.getTextSize(label, cv2.FONT_HERSHEY_SIMPLEX, 0.5, 1)
        cv2.rectangle(img, (x1, y1 - label_h - 5), (x1 + label_w, y1), color, -1)
        cv2.putText(img, label, (x1, y1 - 5), cv2.FONT_HERSHEY_SIMPLEX, 0.5, (255, 255, 255), 1)
    
    if output_path:
        cv2.imwrite(output_path, img)
        print(f"Output saved to {output_path}")
    else:
        cv2.imshow("Detections", img)
        cv2.waitKey(0)
        cv2.destroyAllWindows()


def main():
    parser = argparse.ArgumentParser(description="Test TFLite model inference")
    parser.add_argument("--model", required=True, help="Path to TFLite model")
    parser.add_argument("--image", required=True, help="Path to test image")
    parser.add_argument("--labels", help="Path to labels file")
    parser.add_argument("--conf-threshold", type=float, default=0.25, help="Confidence threshold")
    parser.add_argument("--iou-threshold", type=float, default=0.45, help="NMS IoU threshold")
    parser.add_argument("--output", help="Output image path")
    parser.add_argument("--benchmark", type=int, default=0, help="Number of benchmark runs")
    
    args = parser.parse_args()
    
    # Load labels
    if args.labels and os.path.exists(args.labels):
        with open(args.labels, 'r') as f:
            classes = [line.strip() for line in f.readlines()]
    else:
        classes = DEFAULT_CLASSES
    
    # Load model
    interpreter, input_details, output_details = load_tflite_model(args.model)
    
    # Get input size
    input_shape = input_details[0]['shape']
    input_size = input_shape[1]  # Assuming NHWC format
    
    # Preprocess image
    input_data, original_shape, scale, pad = preprocess_image(args.image, input_size)
    
    # Run inference
    output, inference_time = run_inference(interpreter, input_details, output_details, input_data)
    print(f"\nInference time: {inference_time:.2f} ms")
    
    # Benchmark if requested
    if args.benchmark > 0:
        times = []
        for _ in range(args.benchmark):
            _, t = run_inference(interpreter, input_details, output_details, input_data)
            times.append(t)
        print(f"Benchmark ({args.benchmark} runs): avg={np.mean(times):.2f}ms, std={np.std(times):.2f}ms")
    
    # Postprocess
    detections = postprocess_detections(
        output,
        conf_threshold=args.conf_threshold,
        iou_threshold=args.iou_threshold,
        num_classes=len(classes),
    )
    
    print(f"\nDetections: {len(detections)}")
    for det in detections:
        class_name = classes[det["class_id"]] if det["class_id"] < len(classes) else f"class_{det['class_id']}"
        print(f"  - {class_name}: {det['confidence']:.3f} @ ({det['x']:.3f}, {det['y']:.3f})")
    
    # Draw and save/show
    if len(detections) > 0 or args.output:
        draw_detections(args.image, detections, classes, args.output)


if __name__ == "__main__":
    main()
