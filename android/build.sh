#!/bin/bash
set -eu
cd "$(dirname "$0")"
export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
sdk="$HOME/Library/Android/sdk"
export PATH="$JAVA_HOME/bin:$sdk/build-tools/36.0.0:$PATH"
jar="$sdk/platforms/android-37.0/android.jar"
mkdir -p classes dex
javac -encoding UTF-8 -source 8 -target 8 -classpath "$jar" -d classes Grid.java
d8 --lib "$jar" --min-api 28 --output dex classes/local/lightgrid/tv/*.class
aapt package -f -M AndroidManifest.xml -A assets -S res -0 mp4 -I "$jar" -F raw.apk
(cd dex && zip -q -u ../raw.apk classes.dex)
zipalign -f 4 raw.apk aligned.apk
if [ ! -f local.jks ];then umask 077; keytool -genkeypair -alias test -keyalg RSA -keystore local.jks -storepass android -keypass android -dname CN=LocalGray -validity 3650;fi
apksigner sign --ks local.jks --ks-pass pass:android --out ../LightGrid.apk aligned.apk
apksigner verify --verbose ../LightGrid.apk | head -5
