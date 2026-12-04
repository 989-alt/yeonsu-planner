# 연수 차시 계획표

선생님들이 함께 짜는 연수 차시 계획표입니다. 화면은 GitHub Pages로 띄우고, 로그인·초대·권한·실시간 저장은 Supabase가 맡습니다.

## 처음 한 번 설정

1. Supabase에서 프로젝트를 만들고 SQL Editor에 `supabase/schema.sql`을 통째로 붙여 넣어 실행합니다.
2. Supabase의 Authentication > Emails > SMTP Settings에서 직접 쓰는 메일 발송 서비스(custom SMTP)를 연결한 뒤, Sign In / Providers > Email에서 "Confirm email"을 켭니다. 기본 메일 발송은 프로젝트 팀원 주소로만 가므로 SMTP 연결 없이 켜면 다른 사람은 가입할 수 없습니다.
3. Supabase의 Authentication > URL Configuration의 Site URL에 이 페이지 주소를 넣고, Redirect URLs에 `https://yeonsu-planner.vercel.app/**`를 추가합니다.
4. `config.js`에 프로젝트 주소와 공개 키(publishable 또는 anon)를 넣습니다. service_role 키는 넣지 않습니다.
5. 이 저장소의 Settings > Pages에서 main 브랜치를 배포합니다.

## 권한

- 소유자: 계획표를 만든 사람. 초대 링크를 만들고 권한을 바꾸거나 내보냅니다.
- 편집자: 내용을 함께 고칩니다.
- 뷰어: 실시간으로 보기만 합니다.
- 초대받지 않은 사람은 로그인해도 계획표를 볼 수 없습니다. 이 규칙은 화면이 아니라 데이터베이스(RLS)에서 막습니다.
