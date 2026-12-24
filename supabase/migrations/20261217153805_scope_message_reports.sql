begin;

-- Preserve the existing report flow for posts, profiles, comments and stories.
-- Message reports additionally require that the reporter belongs to the chat,
-- preventing arbitrary message UUIDs from being submitted by unrelated users.
drop policy if exists "Users can submit reports" on public.content_reports;

create policy "Users can submit reports"
  on public.content_reports for insert to authenticated
  with check (
    reporter_id = (select auth.uid())
    and (
      target_type <> 'message'
      or exists (
        select 1
        from public.messages m
        where m.id = target_id
          and public.is_conversation_member(m.conversation_id)
      )
    )
  );

commit;;
