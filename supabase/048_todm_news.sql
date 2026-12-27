begin;
create table public.todm_news (
 id uuid primary key default gen_random_uuid(),
 author_id uuid not null default auth.uid() references auth.users(id),
 title text not null check(length(btrim(title)) between 1 and 200),
 summary text not null check(length(summary)<=1000),
 body text not null check(length(body)<=30000),
 category text not null check(category in ('Литература','Новости Архива','Обновления сайта','TODM Games','Анонсы','Предзаказы')),
 image text check(image is null or (image ~* '^images/[a-z0-9_./ -]+\.(jpg|jpeg|png|webp)$' and position('..' in image)=0)),
 published boolean not null default false,
 published_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create function public.todm_news_author() returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.account_access where user_id=auth.uid() and is_author and not is_banned)
$$;
revoke all on function public.todm_news_author() from public,anon,authenticated;
grant execute on function public.todm_news_author() to authenticated,anon;
alter table public.todm_news enable row level security;
revoke all on public.todm_news from public,anon,authenticated;
grant select(id,title,summary,body,category,image,published,published_at,updated_at) on public.todm_news to anon;
grant select on public.todm_news to authenticated;
grant insert(title,summary,body,category,image,published,published_at),update(title,summary,body,category,image,published,published_at,updated_at),delete on public.todm_news to authenticated;
create policy todm_news_public_read on public.todm_news for select to anon,authenticated using(published and published_at<=now());
create policy todm_news_author_read on public.todm_news for select to authenticated using(author_id=auth.uid() and public.todm_news_author());
create policy todm_news_author_insert on public.todm_news for insert to authenticated with check(author_id=auth.uid() and public.todm_news_author());
create policy todm_news_author_update on public.todm_news for update to authenticated using(author_id=auth.uid() and public.todm_news_author()) with check(author_id=auth.uid() and public.todm_news_author());
create policy todm_news_author_delete on public.todm_news for delete to authenticated using(author_id=auth.uid() and public.todm_news_author());
create index todm_news_public_order on public.todm_news(published_at desc,id) where published;
commit;

