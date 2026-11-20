#!/usr/bin/env bash
# Prints the number of images in the phone MediaStore (gallery).
# Run before and after "Camera: capture"; the count must not change.
export PATH="$PATH:/c/Users/Kenn/AppData/Local/Android/Sdk/platform-tools"
adb shell content query --uri content://media/external/images/media --projection _id | wc -l
