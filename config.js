// Supabase 프로젝트 주소와 공개(publishable/anon) 키를 넣습니다.
// 두 값은 브라우저에 공개되어도 되는 값입니다. service_role 키는 절대 넣지 마세요.
window.PLANNER_CONFIG = {
  url: "https://pchkveukhepnrdtgrzec.supabase.co",
  key: "sb_publishable_4yJ2RIB8f-U3kMGntiYDjQ_rFfd7bpy",
  // Vercel에서 열 때는 같은 주소의 이 경로를 거쳐 Supabase로 보냅니다 (vercel.json 참고)
  proxy: "/sb"
};
