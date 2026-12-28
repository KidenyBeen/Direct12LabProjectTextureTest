# 3D Game Programming 04 과제 | 하늘의 제왕

## 프로젝트 목표와 의도

Direct3D 12 강의에서 배운 텍스처 바인딩을 실제 게임에 적용하는 것이 목표였습니다. 텍스처를 메시의 표면 색으로 사용하는 데서 출발해, HLSL로 지형 높이와 재질을 계산하고 파이어볼을 그리며 UI 선택까지 처리했습니다. 각 기능에 필요한 리소스를 어떤 셰이더 단계에서 어떻게 읽을지 직접 설계했습니다.

비행 게임에서 넓은 야외 공간을 표현하기 위해 지형 메시 하나를 재사용했습니다. 카메라 주변에 같은 그리드를 유지하면서 이동에 맞춰 HeightMap을 읽는 위치를 바꾸면, 여러 지형 메시를 메모리에 올리지 않고도 넓은 대지를 가로지르는 인상을 줄 수 있습니다. 여기에 큐브맵 스카이박스를 적용하고, ShaderToy에서 참고한 불꽃 표현을 HLSL 빌보드에 옮겨 마법을 발사하는 비행 슈팅을 구현했습니다.

## 프로젝트 개요

| 항목 | 내용 |
| --- | --- |
| 프로젝트 | 하늘의 제왕, 3D 비행 슈팅 |
| 제작 시기 | 2024년 3D 게임프로그래밍 2 강의 과제 |
| 기술 | C++, Win32, Direct3D 12, HLSL, DDS |
| 개발 환경 | Windows, Visual Studio 2022 도구 집합(v143), Windows SDK |

## 플레이 영상

플레이 영상은 촬영 후 이 위치에 추가합니다.

<!-- VIDEO: 공개 영상 URL이 준비되면 위 문장을 [플레이 영상 보기](URL)로 교체 -->

## 프로젝트 구조

아래 트리는 실행 중 구성 요소가 맡는 역할을 보여줍니다. 클래스 상속 관계는 이어지는 표에 정리했습니다.

```text
CGameFramework
├─ CScene
│  ├─ Root Signature, CBV/SRV Descriptor Heap, 광원 상수 버퍼
│  ├─ CSkyBox → CSkyBoxMesh + CSkyBoxShader + TextureCube
│  ├─ CTerrainGridObject → CTerrainGridMesh + CTerrainShader + 지형 DDS 5장
│  └─ CObjectsShader → 적 기체 배치와 렌더링
├─ CAirplanePlayer
│  ├─ CCamera 파생 클래스 → View / Projection / Terrain UV Offset
│  └─ CFireBallObject 풀 → CTexturedRectMesh + CFireBallShader
└─ CUIObject → 화면 사각형 메시 + CUIShader + 색상 ID 타깃
```

| 계층 | 클래스와 역할 |
| --- | --- |
| 실행 | [CGameFramework](GameFramework.cpp)가 Win32 입력, D3D12 장치 및 스왑 체인, 명령 제출과 프레임 동기화를 관리합니다. [CScene](Scene.cpp)은 루트 시그니처와 SRV 힙을 만들고 장면을 구성하며 투사체 명중을 확인합니다. |
| 오브젝트 | [CGameObject](Object.h)의 파생 클래스에 지형, 스카이박스, UI, 파이어볼이 있습니다. 플레이어는 `CGameObject → CPlayer → CAirplanePlayer`로 확장됩니다. |
| 리소스 | `CMesh`의 파생 클래스가 정점·인덱스 데이터를 구성하고, `CMaterial`이 `CTexture`와 `CShader`를 묶습니다. `CTexture`는 DDS 리소스 및 SRV 핸들을 보관합니다. |
| 렌더링 | [CShader](Shader.h)의 파생 클래스가 오브젝트 종류에 맞는 입력 레이아웃과 PSO를 준비합니다. 실제 정점 변환과 샘플링은 [Shaders.hlsl](Shaders.hlsl)에 정의되어 있습니다. |

## 주요 기능

### 카메라를 따라가는 단일 지형 메시

1. `CTerrainGridMesh`는 XZ 평면에 257 × 257셀을 만들고, 정점마다 위치, 노멀, 두 UV 세트를 전달합니다. 현재 코드는 2,500 × 2,500 월드 단위의 그리드와 0~1 범위의 기본 UV를 사용합니다.
2. `CPlayer::Update`는 프레임 이동량의 XZ 성분을 2,500으로 나눕니다. `CCamera::SetTerrainUVOffset`가 이를 누적하고, 카메라 상수 버퍼를 통해 `gvTerrainUVOffset`을 셰이더에 전달합니다.
3. `VSTerrainMain`은 기본 UV에 오프셋을 더한 위치에서 HeightMap의 mip 0을 읽습니다. 샘플을 `(height × 2 − 1) × 100`으로 변환해 정점 Y에 적용합니다.
4. View 변환에 들어가는 위치의 동차 좌표를 `w=0`으로 넣어 카메라의 평행 이동을 제외합니다. 카메라 회전을 적용하고 Y에서 카메라 고도를 직접 빼서 상승·하강에 따른 거리 변화는 유지합니다. XZ 이동은 UV 스크롤로 표현합니다.
5. `PSTerrainMain`은 이동한 UV로 기본 색과 알파 맵을 읽고, 반복 UV로 디테일 텍스처를 읽습니다. 기본 색에 디테일을 곱한 뒤 알파 마스크에 따라 용암 디테일을 더합니다.

랩 샘플러로 같은 텍스처 영역을 반복하므로 이동 거리가 늘어도 지형 메시 수는 하나로 유지됩니다. 현재 구현의 높이 변위는 GPU 렌더링 경로에서 계산되며, 비행체와 지형의 높이 충돌은 구현 범위 밖이었습니다.

### 텍스처 로딩과 바인딩

`CTerrainGridObject`가 DDS 5장을 로드하고 `CScene::CreateShaderResourceViews`로 연속된 SRV를 생성합니다. 지형 머티리얼이 루트 파라미터 6의 디스크립터 테이블을 바인딩하면 VS와 PS가 각 레지스터에서 필요한 텍스처를 읽습니다.

| 레지스터 | 리소스 | 소비 단계 |
| --- | --- | --- |
| `t25` | `HeightMap.dds` | VS 정점 높이 |
| `t26` | `Base_Texture.dds` | PS 기본 색 |
| `t27`, `t28` | `Detail_Texture_7.dds`, `Lava(Diffuse).dds` | PS 표면 디테일 |
| `t29` | `HeightMap2(Flipped)Alpha.dds` | PS 디테일 혼합 마스크 |
| `t13` | `cubemap_Albedo.dds` | 스카이박스 PS |
| `t30` | `fireball.dds` | 파이어볼 PS의 노이즈 샘플 |

### 스카이박스와 비행 조작

`CSkyBox`는 카메라 위치를 중심으로 큐브를 배치합니다. 전용 셰이더가 로컬 방향 벡터를 사용해 `TextureCube`를 샘플링하므로 카메라 회전에 맞춰 배경 방향이 바뀝니다. 플레이어의 이동과 회전은 `CPlayer`에서 처리하며 1인칭, 우주선, 3인칭 카메라 모드를 전환할 수 있습니다.

### 파이어볼 빌보드와 명중 처리

- 발사 시 `CAirplanePlayer::ShootFireBall`이 미리 생성한 20개 투사체 중 비활성 객체를 골라 기체 앞에서 발사합니다. 활성 투사체는 발사 방향으로 전진합니다.
- `CFireBallObject::Render`는 투사체에서 카메라를 향하는 방향을 구하고 외적으로 Right와 Up을 재계산합니다. 그래서 월드의 사각형이 비행 시점에 맞춰 카메라를 향합니다.
- `PSBillBoardMain`에는 ShaderToy에서 참고한 불꽃 표현을 HLSL로 옮겼습니다. 픽셀별 카메라 광선과 여러 반경의 구가 만나는 점을 찾고, 시간에 따라 회전하는 노이즈와 밝기를 누적해 불꽃의 입체감을 표현합니다. 어두운 픽셀은 `clip`으로 제거합니다.
- `CScene::CheckObjectByBulletCollisions`는 활성 파이어볼의 충돌 구와 적 기체의 경계 상자를 검사합니다. 명중하면 적을 비활성화하고 파이어볼을 재사용 가능한 상태로 돌립니다.

### 텍스처 메뉴와 MRT 색상 피킹

3D 장면에서 마우스로 오브젝트를 고를 때는 보통 마우스의 화면 좌표를 View·Projection의 역변환으로 월드 공간에 복원해 광선을 만듭니다. 이 광선과 후보 오브젝트의 경계 또는 메시를 교차 검사하고, 필요하면 광선을 오브젝트의 로컬 공간으로 변환합니다. 여러 오브젝트에 닿으면 보통 가장 가까운 교차점을 선택합니다.

이 프로젝트의 UI는 화면 좌표에서 그리므로, **마우스 아래에 그려진 픽셀에 UI 요소의 ID를 기록**하는 방식을 사용했습니다. [`CUIObject`](Object.cpp)는 각 UI 메시의 속성으로 `m_pxmf4IndexColor`를 보관합니다. [`PSUIMain`](Shaders.hlsl)은 MRT(Multiple Render Targets)로 화면에 보일 색을 `SV_Target0`에, 요소의 ID 색을 `SV_Target1`에 동시에 출력합니다. 버튼 이미지 자체의 색과 선택에 쓰는 색상 ID는 별개입니다.

| ID 색 (RGB) | 요소 | 판정 후 동작 |
| --- | --- | --- |
| 빨강 (255, 0, 0) | 시작 버튼 | 호버 색 변경, 클릭 시 비행 시작 |
| 초록 (0, 255, 0) | 도움말 버튼 | 호버 색 변경, 클릭 시 도움말 표시 |
| 자홍 (255, 0, 255) | 도움말 본문 | 포인터가 본문 위에 있을 때만 휠 스크롤 적용 |
| 파랑 (0, 0, 255) | 제목 | 표시 전용 |

1. `CopyFromTexture`가 마우스 위치의 ID 타깃 1×1 영역을 `CopyTextureRegion`으로 READBACK 버퍼에 복사합니다.
2. 프레임에서 GPU 작업이 끝난 뒤 `CopyFromReadbackBuffer`가 픽셀 값을 읽습니다. 이전 `m_pfSelect` 상태를 지우고 RGB와 일치하는 요소를 선택 상태로 갱신합니다.
3. UI 픽셀 셰이더는 선택 상태를 받아 표시색을 어둡게 합니다. [`CGameFramework`](GameFramework.cpp)의 클릭 처리는 시작·도움말의 선택 상태를 확인하고, 휠 입력은 `CUIObject::SetScroll`이 도움말 본문의 선택 상태(`m_pfSelect[3]`)를 확인한 뒤 UV의 V 오프셋에 반영합니다.

이 방식에서는 화면을 그리는 과정에 선택 영역도 함께 기록합니다. CPU에서 기하 교차를 계산하는 대신 ID용 렌더 타깃과 GPU→CPU 읽기 완료 시점이 필요합니다.

## 트러블슈팅

### 비행 중 지형 높이가 출렁이던 문제

제출 당시에는 작은 이동에도 지형 표면이 파도처럼 움직였습니다. 보고서에는 UV 이동과 정점 샘플링을 원인 후보로 남겼습니다. 이후 높이와 재질이 각기 어떤 텍스처를 읽는지 추적하면서 실제 오류를 찾았습니다.

1. DDS 로딩 순서와 HLSL 레지스터를 대조했습니다. `t25`에 HeightMap, `t26`에 Base Texture가 바인딩되어 있었습니다.
2. `VSTerrainMain`에서 `SampleLevel`의 호출 대상을 확인했습니다. 높이를 계산하는 코드가 `gtxtBaseTextures`를 읽어 색 텍스처의 R 값으로 정점 Y를 만들고 있었습니다.
3. 샘플링 대상을 `gtxtTerrainTextures`로 교체했습니다. 높이 변위에는 `t25`가, 기본 색에는 `t26`이 사용됩니다. [수정 커밋 보기](https://github.com/KidenyBeen/Direct12LabProjectTextureTest/commit/b97031c)

## 빌드와 조작

Visual Studio 2022에서 [LabProject08-0-1.sln](LabProject08-0-1.sln)을 열고 `x64`로 빌드합니다. 실행 시 저장소 루트를 작업 디렉터리로 사용하면 `Model/`과 `Skybox/`의 상대 경로 리소스를 읽을 수 있습니다.

| 입력 | 동작 |
| --- | --- |
| 시작 클릭 또는 F5 | 비행 시작 |
| 방향키 | 전후좌우 이동 |
| Page Up / Page Down | 상승 / 하강 |
| 마우스 드래그 | 기체 회전 |
| Ctrl 키를 뗄 때 | 파이어볼 발사 |
| F1 / F2 / F3 | 카메라 모드 전환 |
| Esc | 메뉴로 돌아가기 |
| 도움말에서 마우스 휠 | 조작 안내 스크롤 |

## 참고 자료

- 2024년 3D 게임프로그래밍 2 과제 01 제출 보고서, 안재모
- ShaderToy 파이어볼 표현을 참고해 HLSL에 적용했습니다. 원본 셰이더의 개별 링크는 확인되지 않았습니다.
