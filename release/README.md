# Atlas release controller

GitHub Actions에서 승인한 PR을 병합하고 운영 버전을 확인하는 재사용 워크플로입니다. 호출 저장소의 기본 브랜치에 `.atlas/release.json`을 두고 상태 URL과 배포 버전 URL을 지정합니다. 대상 URL은 HTTPS여야 하며 버전 응답은 전체 SHA를 담은 `revision` 필드를 제공해야 합니다.

```json
{
  "statusUrl": "https://example.com/games/status.json",
  "deployUrls": ["https://example.com/games/version.json"]
}
```

상태 응답에는 최근 `at`, `players`, `held`, `inRound`가 필요합니다. CI는 해당 PR head SHA에서 GitHub Actions의 `atlas-release-checks`라는 검사를 실행해야 합니다. 이 검사는 호출 저장소에서 실제 테스트를 수행하도록 구성합니다.

PR에 `deploy-queue` 라벨을 붙이고 초안을 해제한 다음, 저장소 소유자가 현재 전체 SHA로 `/atlas approve <SHA>` 댓글을 작성합니다. `/atlas revoke <SHA>`로 철회할 수 있습니다. 소유자의 해당 SHA 승인 리뷰도 인정합니다. SHA가 바뀌면 다시 승인해야 합니다. 조직 소유 저장소는 별도의 승인자 설계가 필요합니다.

워크플로는 신뢰된 기본 브랜치에서 실행하고 PR 코드를 실행하지 않습니다. 설정과 워크플로 변경, 인증·결제·배포 설정 등 보호 경로는 자동 병합을 보류합니다. 병합 전 상태를 두 번 확인하고 일반 GitHub 병합 API를 사용합니다. 병합 전에 검증 대기 라벨을 남기므로 실행이 중단되어도 다음 실행에서 복구할 수 있습니다. 모든 운영 주소의 버전을 확인한 뒤에만 대기 라벨을 제거합니다.

호출 저장소의 정기 실행과 승인 댓글 이벤트가 재시도를 담당합니다. 배포 제공자의 자동 배포 연결은 별도로 필요합니다. 제공자가 배포하지 않거나 상태를 읽을 수 없으면 검증 대기로 남깁니다. 자격 증명과 보호 규칙은 변경하지 않습니다.

테스트는 `node --test release/*.test.mjs`로 실행합니다. 운영 연결 전 `node release/controller.mjs --dry`로 읽기 전용 점검이 가능합니다.
