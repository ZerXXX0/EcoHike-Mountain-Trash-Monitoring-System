# Mountain Trash Monitor - TFLite Conversion Tools

Python tools for converting YOLOv12 models to TFLite format for mobile deployment.

## Features

- **PyTorch → ONNX → TFLite** conversion pipeline
- **INT8/FP16 quantization** for smaller models
- **Representative dataset** calibration for INT8
- **Postprocessing** utilities for mobile integration
- **Test inference** to validate converted models

## Requirements

- Python 3.10+
- PyTorch 2.0+
- TensorFlow 2.15+
- ultralytics (YOLOv8/v12)
- onnx, onnx-tf

## Installation

```bash
cd tools
pip install -r requirements.txt
```

## Usage

### 1. Convert YOLOv12 to TFLite

```bash
python convert_to_tflite.py \
    --weights path/to/yolov12.pt \
    --output yolov12.tflite \
    --img-size 640 \
    --quantize fp16
```

Options:
- `--weights`: Path to YOLOv12 PyTorch weights
- `--output`: Output TFLite model path
- `--img-size`: Input image size (default: 640)
- `--quantize`: Quantization type (none, fp16, int8)
- `--calib-images`: Directory of calibration images for INT8

### 2. Test TFLite Inference

```bash
python test_inference.py \
    --model yolov12.tflite \
    --image test.jpg \
    --labels labels.txt
```

### 3. Generate Representative Dataset

```bash
python generate_calibration_data.py \
    --images-dir path/to/images \
    --output calibration_data.npy \
    --num-samples 100
```

## Supported Quantization

| Type | Size | Accuracy | Speed |
|------|------|----------|-------|
| FP32 | 100% | 100% | 1x |
| FP16 | 50% | ~99% | 1.5x |
| INT8 | 25% | ~95-98% | 2-4x |

## Model Architecture Notes

YOLOv12 output format:
- Shape: `[1, num_detections, 5 + num_classes]`
- Format: `[x, y, w, h, obj_conf, class_scores...]`
- Coordinates are normalized (0-1)

## Postprocessing Pipeline

1. Decode bounding boxes
2. Apply confidence threshold
3. Perform class-wise NMS
4. Convert to final detections

## Files

- `convert_to_tflite.py` - Main conversion script
- `test_inference.py` - Test converted model
- `quantization.py` - Quantization utilities
- `postprocess.py` - Postprocessing for mobile
- `generate_calibration_data.py` - INT8 calibration data
- `requirements.txt` - Python dependencies

## License

MIT
