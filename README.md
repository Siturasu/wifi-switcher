# Wi-Fi Switcher

같은 SSID에 서로 다른 비밀번호를 사용하는 두 장소를 위한 macOS 메뉴바 앱 비밀번호는 Mac 키체인에 저장

## 보안 참고

연결할 때 macOS `networksetup -setairportnetwork` 명령에 비밀번호를 인자로 넘깁니다. 명령이 실행되는 동안 같은 Mac의 다른 사용자 계정이 `ps`로 비밀번호를 볼 수 있습니다. 한 사람만 쓰는 Mac에서 사용하세요. 취약점 신고는 [SECURITY.md](SECURITY.md)를 보세요.
