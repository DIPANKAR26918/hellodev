# Developer posts and feed

## Scope

The first social-content milestone delivers a persisted public feed and a working post composer. It supports four content types:

- Build log
- Project showcase
- Technical discussion
- Collaboration request

A post can include a title, body, repository URL, live-project URL, and up to eight technology labels. Project showcases require a title in the client. The database remains the final authority for content limits and accepted post types.

Likes, comments, media uploads, follows, saved posts, notifications, and messaging are deliberately separate milestones. They are not simulated in the feed.

## Data model

The public posts table belongs to the public profiles table through author_id. The profile relationship is embedded in the feed query using the posts_author_id_fkey foreign key. The feed is ordered by created_at descending and currently loads the latest 30 posts.

The repository owns all Supabase reads and writes. Widgets do not create clients or send database queries directly. The postsFeedProvider exposes the latest feed to the UI and is invalidated after a successful create or delete.

## Authorization

Row Level Security is enabled on public.posts.

- Anonymous and authenticated users may read public posts.
- Only authenticated users may insert a post whose author_id equals auth.uid().
- Updates and deletes are limited to the post owner.
- The client also filters deletes by the current user's ID; RLS remains the enforcement boundary.

The public author relationship only returns profile fields intended for public display. Email addresses and authentication data are never selected.

## Operational notes

The hosted HelloDev project already contains the posts table and the create_developer_posts migration. The migration file in this repository records that existing schema change; this feature does not re-run or mutate the hosted schema.

Keep every migration already applied to the hosted project represented under supabase/migrations. Do not apply the posts migration a second time to the hosted project.
