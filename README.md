# 구름섬 알도둑단

잠든 수호자 곁에서 알을 훔쳐 내 둥지섬까지 달아나는 Roblox 오리지널 게임입니다.
`CloudIsleEggCrew.rbxl`을 Roblox Studio에서 열고 **Play(F5)** 를 누르면 됩니다.

- **흐름**: 바람 물레로 질주력 훈련 → 원정 → 살금살금 접근해 알 훔치기 → 도주 → 부화 → 초당 수입 → 강화 → 더 먼 섬
- **기척**: 조용히 접근할수록 수호자가 늦게 깨어납니다.
- **조작**: `C` 살금살금, `H` 귀환, 알 옆에서 `E` 훔치기 (모바일·패드는 화면 버튼)
- **밸런스 수정**: `ReplicatedStorage > Shared > Config` (`src/shared/Config.luau`)

## 저장 기능
게시한 뒤 Studio의 *Game Settings > Security > Enable Studio Access to API Services* 를 켜면 Studio에서도 저장됩니다.
개인 섬이 8개이므로 게시할 때 서버 최대 인원을 8명 이하로 설정하세요.

## 다시 빌드하기 ([Lune](https://github.com/lune-org/lune) 0.8.9)
```
lune run tools/build.luau      # rbxl 생성 (월드 + 스크립트)
lune run tools/simulate.luau   # 모의 런타임으로 게임 흐름 검증
```
