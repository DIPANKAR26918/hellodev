begin;

create or replace function app_private.remove_follow_relationships_on_block()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.follows
  where (follower_id = new.blocker_id and following_id = new.blocked_id)
     or (follower_id = new.blocked_id and following_id = new.blocker_id);
  return new;
end;
$$;

revoke all on function app_private.remove_follow_relationships_on_block() from public, anon, authenticated;
drop trigger if exists remove_follow_relationships_on_block on public.user_blocks;
create trigger remove_follow_relationships_on_block
  after insert on public.user_blocks
  for each row execute function app_private.remove_follow_relationships_on_block();

commit;;
