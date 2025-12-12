"""
YOLOv12 to TFLite Conversion Script

Converts YOLOv12 PyTorch model to TFLite format for mobile deployment.
Supports FP32, FP16, and INT8 quantization.

Usage:
    python convert_to_tflite.py --weights yolov12.pt --output yolov12.tflite
"""

import argparse
import os
import sys
from pathlib import Path

import numpy as np
import tensorflow as tf
from ultralytics import YOLO


def convert_yolo_to_onnx(weights_path: str, output_path: str, img_size: int = 640):
    """Export YOLOv12 model to ONNX format."""
    print(f"Loading YOLOv12 model from {weights_path}...")
    model = YOLO(weights_path)
    
    print(f"Exporting to ONNX (image size: {img_size}x{img_size})...")
    model.export(
        format="onnx",
        imgsz=img_size,
        simplify=True,
        opset=12,
        dynamic=False,
    )
    
    # The exported file will be in the same directory as weights
    onnx_path = Path(weights_path).with_suffix('.onnx')
    return str(onnx_path)


def convert_onnx_to_tflite(
    onnx_path: str,
    output_path: str,
    quantize: str = "none",
    calib_data: np.ndarray = None,
):
    """Convert ONNX model to TFLite format."""
    import onnx
    from onnx_tf.backend import prepare
    
    print(f"Loading ONNX model from {onnx_path}...")
    onnx_model = onnx.load(onnx_path)
    
    # Convert to TensorFlow SavedModel
    print("Converting ONNX to TensorFlow SavedModel...")
    tf_rep = prepare(onnx_model)
    
    saved_model_dir = output_path.replace('.tflite', '_saved_model')
    tf_rep.export_graph(saved_model_dir)
    
    # Convert SavedModel to TFLite
    print("Converting SavedModel to TFLite...")
    converter = tf.lite.TFLiteConverter.from_saved_model(saved_model_dir)
    
    # Apply quantization
    if quantize == "fp16":
        print("Applying FP16 quantization...")
        converter.optimizations = [tf.lite.Optimize.DEFAULT]
        converter.target_spec.supported_types = [tf.float16]
        
    elif quantize == "int8":
        print("Applying INT8 quantization...")
        converter.optimizations = [tf.lite.Optimize.DEFAULT]
        converter.target_spec.supported_ops = [tf.lite.OpsSet.TFLITE_BUILTINS_INT8]
        converter.inference_input_type = tf.int8
        converter.inference_output_type = tf.int8
        
        if calib_data is not None:
            def representative_dataset():
                for sample in calib_data:
                    yield [sample.astype(np.float32)]
            converter.representative_dataset = representative_dataset
    
    # Convert
    tflite_model = converter.convert()
    
    # Save
    print(f"Saving TFLite model to {output_path}...")
    with open(output_path, 'wb') as f:
        f.write(tflite_model)
    
    # Print model size
    model_size = os.path.getsize(output_path) / (1024 * 1024)
    print(f"Model size: {model_size:.2f} MB")
    
    return output_path


def convert_yolo_direct(
    weights_path: str,
    output_path: str,
    img_size: int = 640,
    quantize: str = "none",
):
    """Direct YOLOv12 to TFLite conversion using ultralytics."""
    print(f"Loading YOLOv12 model from {weights_path}...")
    model = YOLO(weights_path)
    
    # Determine format based on quantization
    if quantize == "int8":
        export_format = "tflite"
        print("Note: INT8 quantization via ultralytics requires representative dataset")
    else:
        export_format = "tflite"
    
    print(f"Exporting to TFLite (image size: {img_size}x{img_size})...")
    model.export(
        format=export_format,
        imgsz=img_size,
        int8=(quantize == "int8"),
        half=(quantize == "fp16"),
    )
    
    # The exported file will be in the same directory as weights
    tflite_path = Path(weights_path).with_suffix('_float32.tflite')
    if quantize == "fp16":
        tflite_path = Path(weights_path).with_suffix('_float16.tflite')
    elif quantize == "int8":
        tflite_path = Path(weights_path).with_suffix('_int8.tflite')
    
    # Move to output path if different
    if str(tflite_path) != output_path:
        import shutil
        # Find the actual output file
        possible_paths = list(Path(weights_path).parent.glob("*.tflite"))
        if possible_paths:
            shutil.move(str(possible_paths[0]), output_path)
            print(f"Model saved to {output_path}")
    
    # Print model size
    if os.path.exists(output_path):
        model_size = os.path.getsize(output_path) / (1024 * 1024)
        print(f"Model size: {model_size:.2f} MB")
    
    return output_path


def load_calibration_data(calib_dir: str, img_size: int = 640, num_samples: int = 100):
    """Load calibration images for INT8 quantization."""
    import cv2
    
    calib_path = Path(calib_dir)
    if not calib_path.exists():
        print(f"Calibration directory not found: {calib_dir}")
        return None
    
    images = list(calib_path.glob("*.jpg")) + list(calib_path.glob("*.png"))
    images = images[:num_samples]
    
    if len(images) == 0:
        print("No calibration images found")
        return None
    
    print(f"Loading {len(images)} calibration images...")
    calib_data = []
    
    for img_path in images:
        img = cv2.imread(str(img_path))
        img = cv2.cvtColor(img, cv2.COLOR_BGR2RGB)
        img = cv2.resize(img, (img_size, img_size))
        img = img.astype(np.float32) / 255.0
        img = np.expand_dims(img, axis=0)
        calib_data.append(img)
    
    return np.array(calib_data)


def main():
    parser = argparse.ArgumentParser(description="Convert YOLOv12 to TFLite")
    parser.add_argument("--weights", required=True, help="Path to YOLOv12 weights (.pt)")
    parser.add_argument("--output", required=True, help="Output TFLite path")
    parser.add_argument("--img-size", type=int, default=640, help="Input image size")
    parser.add_argument(
        "--quantize",
        choices=["none", "fp16", "int8"],
        default="none",
        help="Quantization type"
    )
    parser.add_argument("--calib-images", help="Calibration images directory for INT8")
    parser.add_argument(
        "--method",
        choices=["direct", "onnx"],
        default="direct",
        help="Conversion method"
    )
    
    args = parser.parse_args()
    
    # Validate inputs
    if not os.path.exists(args.weights):
        print(f"Error: Weights file not found: {args.weights}")
        sys.exit(1)
    
    # Load calibration data if needed
    calib_data = None
    if args.quantize == "int8" and args.calib_images:
        calib_data = load_calibration_data(args.calib_images, args.img_size)
    
    # Convert
    if args.method == "direct":
        convert_yolo_direct(
            args.weights,
            args.output,
            args.img_size,
            args.quantize,
        )
    else:
        # ONNX intermediate conversion
        onnx_path = convert_yolo_to_onnx(args.weights, args.output, args.img_size)
        convert_onnx_to_tflite(onnx_path, args.output, args.quantize, calib_data)
    
    print("Conversion complete!")


if __name__ == "__main__":
    main()
