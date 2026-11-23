# Task 12: ONNX Runtime's native code finds its Java classes by name (JNI), so R8 must not rename or remove them.
-keep class ai.onnxruntime.** { *; }
