"""
Quantization Utilities

Tools for model quantization and calibration data generation.
"""

import os
from pathlib import Path
from typing import Generator, Tuple

import cv2
import numpy as np


def generate_calibration_data(
    images_dir: str,
    img_size: int = 640,
    num_samples: int = 100,
) -> np.ndarray:
    """
    Generate calibration data for INT8 quantization.
    
    Args:
        images_dir: Directory containing calibration images
        img_size: Target image size
        num_samples: Number of samples to generate
    
    Returns:
        Numpy array of preprocessed images
    """
    images_path = Path(images_dir)
    
    if not images_path.exists():
        raise ValueError(f"Directory not found: {images_dir}")
    
    # Find images
    extensions = ['*.jpg', '*.jpeg', '*.png', '*.bmp']
    image_files = []
    for ext in extensions:
        image_files.extend(images_path.glob(ext))
        image_files.extend(images_path.glob(ext.upper()))
    
    if not image_files:
        raise ValueError(f"No images found in {images_dir}")
    
    # Limit to num_samples
    image_files = image_files[:num_samples]
    print(f"Processing {len(image_files)} images...")
    
    calibration_data = []
    
    for img_path in image_files:
        try:
            img = cv2.imread(str(img_path))
            if img is None:
                continue
            
            # Convert BGR to RGB
            img = cv2.cvtColor(img, cv2.COLOR_BGR2RGB)
            
            # Resize with letterbox
            img = letterbox_resize(img, img_size)
            
            # Normalize to 0-1
            img = img.astype(np.float32) / 255.0
            
            calibration_data.append(img)
            
        except Exception as e:
            print(f"Error processing {img_path}: {e}")
    
    print(f"Generated {len(calibration_data)} calibration samples")
    
    return np.array(calibration_data)


def letterbox_resize(img: np.ndarray, new_size: int) -> np.ndarray:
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
    
    return canvas


def representative_dataset_gen(
    calibration_data: np.ndarray,
) -> Generator[list, None, None]:
    """
    Generator function for TFLite INT8 quantization.
    
    Args:
        calibration_data: Preprocessed calibration images
    
    Yields:
        List containing single image for calibration
    """
    for sample in calibration_data:
        # Add batch dimension
        yield [np.expand_dims(sample, axis=0)]


def save_calibration_data(
    calibration_data: np.ndarray,
    output_path: str,
):
    """Save calibration data to file."""
    np.save(output_path, calibration_data)
    print(f"Saved calibration data to {output_path}")
    print(f"Shape: {calibration_data.shape}")
    print(f"Size: {os.path.getsize(output_path) / (1024 * 1024):.2f} MB")


def load_calibration_data(input_path: str) -> np.ndarray:
    """Load calibration data from file."""
    data = np.load(input_path)
    print(f"Loaded calibration data from {input_path}")
    print(f"Shape: {data.shape}")
    return data


def quantize_model_int8(
    saved_model_dir: str,
    output_path: str,
    calibration_data: np.ndarray,
):
    """
    Quantize TensorFlow SavedModel to INT8 TFLite.
    
    Args:
        saved_model_dir: Path to TensorFlow SavedModel
        output_path: Output TFLite path
        calibration_data: Calibration data for quantization
    """
    import tensorflow as tf
    
    print(f"Loading SavedModel from {saved_model_dir}...")
    converter = tf.lite.TFLiteConverter.from_saved_model(saved_model_dir)
    
    # Configure INT8 quantization
    converter.optimizations = [tf.lite.Optimize.DEFAULT]
    converter.target_spec.supported_ops = [tf.lite.OpsSet.TFLITE_BUILTINS_INT8]
    converter.inference_input_type = tf.int8
    converter.inference_output_type = tf.int8
    
    # Set representative dataset
    def representative_dataset():
        for sample in calibration_data:
            yield [np.expand_dims(sample, axis=0)]
    
    converter.representative_dataset = representative_dataset
    
    print("Converting to INT8 TFLite...")
    tflite_model = converter.convert()
    
    print(f"Saving to {output_path}...")
    with open(output_path, 'wb') as f:
        f.write(tflite_model)
    
    model_size = os.path.getsize(output_path) / (1024 * 1024)
    print(f"Model size: {model_size:.2f} MB")


def quantize_model_fp16(
    saved_model_dir: str,
    output_path: str,
):
    """
    Quantize TensorFlow SavedModel to FP16 TFLite.
    
    Args:
        saved_model_dir: Path to TensorFlow SavedModel
        output_path: Output TFLite path
    """
    import tensorflow as tf
    
    print(f"Loading SavedModel from {saved_model_dir}...")
    converter = tf.lite.TFLiteConverter.from_saved_model(saved_model_dir)
    
    # Configure FP16 quantization
    converter.optimizations = [tf.lite.Optimize.DEFAULT]
    converter.target_spec.supported_types = [tf.float16]
    
    print("Converting to FP16 TFLite...")
    tflite_model = converter.convert()
    
    print(f"Saving to {output_path}...")
    with open(output_path, 'wb') as f:
        f.write(tflite_model)
    
    model_size = os.path.getsize(output_path) / (1024 * 1024)
    print(f"Model size: {model_size:.2f} MB")


def compare_model_outputs(
    model_fp32_path: str,
    model_quantized_path: str,
    test_image_path: str,
) -> Tuple[float, float]:
    """
    Compare outputs of FP32 and quantized models.
    
    Args:
        model_fp32_path: Path to FP32 model
        model_quantized_path: Path to quantized model
        test_image_path: Path to test image
    
    Returns:
        Tuple of (max_diff, mean_diff)
    """
    import tensorflow as tf
    
    # Load models
    interpreter_fp32 = tf.lite.Interpreter(model_path=model_fp32_path)
    interpreter_quantized = tf.lite.Interpreter(model_path=model_quantized_path)
    
    interpreter_fp32.allocate_tensors()
    interpreter_quantized.allocate_tensors()
    
    input_details_fp32 = interpreter_fp32.get_input_details()
    input_details_quantized = interpreter_quantized.get_input_details()
    
    output_details_fp32 = interpreter_fp32.get_output_details()
    output_details_quantized = interpreter_quantized.get_output_details()
    
    # Load and preprocess image
    input_size = input_details_fp32[0]['shape'][1]
    img = cv2.imread(test_image_path)
    img = cv2.cvtColor(img, cv2.COLOR_BGR2RGB)
    img = letterbox_resize(img, input_size)
    img = img.astype(np.float32) / 255.0
    img = np.expand_dims(img, axis=0)
    
    # Run FP32
    interpreter_fp32.set_tensor(input_details_fp32[0]['index'], img)
    interpreter_fp32.invoke()
    output_fp32 = interpreter_fp32.get_tensor(output_details_fp32[0]['index'])
    
    # Run quantized
    if input_details_quantized[0]['dtype'] == np.int8:
        scale = input_details_quantized[0]['quantization'][0]
        zero_point = input_details_quantized[0]['quantization'][1]
        img_q = (img / scale + zero_point).astype(np.int8)
        interpreter_quantized.set_tensor(input_details_quantized[0]['index'], img_q)
    else:
        interpreter_quantized.set_tensor(input_details_quantized[0]['index'], img.astype(input_details_quantized[0]['dtype']))
    
    interpreter_quantized.invoke()
    output_quantized = interpreter_quantized.get_tensor(output_details_quantized[0]['index'])
    
    # Dequantize if needed
    if output_details_quantized[0]['dtype'] == np.int8:
        scale = output_details_quantized[0]['quantization'][0]
        zero_point = output_details_quantized[0]['quantization'][1]
        output_quantized = (output_quantized.astype(np.float32) - zero_point) * scale
    
    # Compare
    diff = np.abs(output_fp32 - output_quantized.astype(np.float32))
    max_diff = np.max(diff)
    mean_diff = np.mean(diff)
    
    print(f"Max difference: {max_diff:.6f}")
    print(f"Mean difference: {mean_diff:.6f}")
    
    return max_diff, mean_diff


if __name__ == "__main__":
    import argparse
    
    parser = argparse.ArgumentParser(description="Generate calibration data")
    parser.add_argument("--images-dir", required=True, help="Directory with calibration images")
    parser.add_argument("--output", required=True, help="Output .npy file path")
    parser.add_argument("--img-size", type=int, default=640, help="Target image size")
    parser.add_argument("--num-samples", type=int, default=100, help="Number of samples")
    
    args = parser.parse_args()
    
    data = generate_calibration_data(
        args.images_dir,
        args.img_size,
        args.num_samples,
    )
    
    save_calibration_data(data, args.output)
