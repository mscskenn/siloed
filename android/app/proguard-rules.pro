# Task 12: ONNX Runtime's native code finds its Java classes by name (JNI), so R8 must not rename or remove them.
-keep class ai.onnxruntime.** { *; }

# Task 13 / 22: AGP 9 R8 full mode strips the no-arg constructor of Firebase ComponentRegistrar
# implementations (firebase-components:16.1.0's consumer rule omits <init>()), which breaks
# ML Kit initialization (SharedPrefManager == null) and image OCR in release builds.
-keep class * implements com.google.firebase.components.ComponentRegistrar {
    <init>();
}

# Task 13: ML Kit text recognition. The non-Latin recognizers are optional classes that are not bundled;
# R8 would otherwise stop on the missing references (from spike/android/app/proguard-rules.pro).
-dontwarn com.google.mlkit.vision.text.chinese.ChineseTextRecognizerOptions$Builder
-dontwarn com.google.mlkit.vision.text.chinese.ChineseTextRecognizerOptions
-dontwarn com.google.mlkit.vision.text.devanagari.DevanagariTextRecognizerOptions$Builder
-dontwarn com.google.mlkit.vision.text.devanagari.DevanagariTextRecognizerOptions
-dontwarn com.google.mlkit.vision.text.japanese.JapaneseTextRecognizerOptions$Builder
-dontwarn com.google.mlkit.vision.text.japanese.JapaneseTextRecognizerOptions
-dontwarn com.google.mlkit.vision.text.korean.KoreanTextRecognizerOptions$Builder
-dontwarn com.google.mlkit.vision.text.korean.KoreanTextRecognizerOptions
