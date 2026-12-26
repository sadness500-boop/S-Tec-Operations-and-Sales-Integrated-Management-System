-- =====================================================================
-- v1.12.2  PC · 휴대폰 · 태블릿 연동(내 기록 동기화) — 15개 프로그램 모두 허용
--   원인: 서버 저장 함수(_sync_push_core)가 근태관리 항목(ams_…)만 받아서
--         다른 프로그램(안전보건 stec_sh_… · 손익 stec_pf_… · 견적 stec_quotes · 업무량 wbe-… · 일일경로 stdr_… 등)의
--         「다른 기기에서도 보이게 저장」이 모두 거절되고 있었음 → 이 기기에만 남음
--   조치: 15개 프로그램의 항목 이름을 모두 허용(형식 검사는 유지) + 바뀐 것만 받는 sync_changes 추가
--   Supabase › SQL Editor 에서 한 번 실행.   Designed & Developed by Rat Rae Choi
-- =====================================================================
create or replace function public._sync_push_core(p_k text, p_v jsonb, p_device text) returns timestamptz
language plpgsql security definer set search_path = public as $$
declare ts timestamptz := now();
begin
  if not public.can_use() then raise exception '사용 권한이 없습니다'; end if;
  -- ams_(근태) · stec_ / st??_(에스텍 프로그램 공통) · wbe-(업무량 산정) · rdx_(자료 추출)
  if p_k !~ '^(ams_|stec_|st[a-z]{2}_|wbe-|wbe_|rdx_)[A-Za-z0-9_.\-]{1,80}$' then raise exception '허용되지 않은 항목: %', left(p_k, 60); end if;
  if length(coalesce(p_v::text,'')) > 20000000 then raise exception '데이터가 너무 큽니다(20MB 초과): %', p_k; end if;
  insert into public.user_data (user_id, k, v, updated_at, device_id)
  values (auth.uid(), p_k, p_v, ts, coalesce(p_device,''))
  on conflict (user_id, k) do update set v = excluded.v, updated_at = ts, device_id = excluded.device_id;
  return ts;
end $$;

-- 마지막으로 받은 때(p_since) 이후 바뀐 항목만 — 각 프로그램이 1분마다 · 화면으로 돌아올 때 가볍게 확인
create or replace function public.sync_changes(p_since timestamptz) returns json
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.can_use() then raise exception '사용 권한이 없습니다'; end if;
  return coalesce((select json_agg(json_build_object('k', k, 'v', v, 'updated_at', updated_at, 'device_id', device_id))
                   from public.user_data where user_id = auth.uid() and updated_at > coalesce(p_since, '-infinity'::timestamptz)), '[]'::json);
end $$;
revoke all on function public._sync_push_core(text, jsonb, text) from public, anon, authenticated;
revoke all on function public.sync_changes(timestamptz) from public, anon;
grant execute on function public.sync_changes(timestamptz) to authenticated;
