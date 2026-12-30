# YTDLMac (Command Line Tools / swiftc Bundle)

1. Unzip into `~/Developer/YTDLMac` so `~/Developer/YTDLMac/build_app.sh` exists.
2. Ensure Command Line Tools (`xcode-select --install`) and Homebrew `yt-dlp` + `ffmpeg` are installed under `/opt/homebrew/bin`.
3. Build and install:
   ```bash
   chmod +x ~/Developer/YTDLMac/build_app.sh
   ~/Developer/YTDLMac/build_app.sh
   rm -rf /Applications/YTDLMac.app
   cp -R ~/Developer/YTDLMac/build/YTDLMac.app /Applications/
   open -a YTDLMac
   ```
