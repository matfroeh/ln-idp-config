# Force pip to only work in virtual environments
export PIP_REQUIRE_VIRTUALENV=true

# Android development with Tauri (installed by the basic_packages role)
if [[ -d "$HOME/Android/Sdk" ]]; then
  export JAVA_HOME=/usr/lib/jvm/java-21-openjdk-amd64
  export ANDROID_HOME="$HOME/Android/Sdk"
  () { [[ -n "$1" ]] && export NDK_HOME="$1" } "$ANDROID_HOME"/ndk/*(NnOn[1])
  export PATH="$PATH:$HOME/.cargo/bin:$ANDROID_HOME/platform-tools"
fi
