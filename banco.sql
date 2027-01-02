-- Agenda de Treinamentos: execute uma única vez no SQL Editor do Supabase.
begin;

create table public.perfis (
  id uuid primary key references auth.users(id) on delete cascade,
  nome text not null default '',
  empresa text not null default '',
  telefone text not null default '',
  cidade text not null default '',
  email text not null default '',
  admin boolean not null default false,
  criado_em timestamptz not null default now()
);

create table public.temas (
  id text primary key,
  nome text not null,
  tipo text not null check (tipo in ('HCSA','HCSP')),
  ativo boolean not null default true,
  pendente boolean not null default false
);

create table public.solicitacoes (
  id uuid primary key default gen_random_uuid(),
  cliente_id uuid not null default auth.uid() references public.perfis(id) on delete cascade,
  tema_id text references public.temas(id),
  tema_outro text,
  quantidade int not null check (quantidade between 1 and 500),
  modalidade text not null check (modalidade in ('presencial','online')),
  data_desejada date not null,
  data_confirmada date,
  dias int not null default 1 check (dias between 1 and 10),
  local text not null default '',
  observacao text not null default '',
  resposta text not null default '',
  status text not null default 'pendente'
    check (status in ('pendente','aprovada','recusada','cancelada')),
  criado_em timestamptz not null default now(),
  check (status <> 'aprovada' or data_confirmada is not null),
  -- Cada treinamento aprovado trava o dia anterior e o posterior (deslocamento):
  -- outro treinamento não pode cair neles. Um dia de viagem pode servir a dois.
  constraint sem_conflito exclude using gist
    (daterange(data_confirmada, data_confirmada + dias + 1) with &&)
    where (status = 'aprovada')
);

create function public.eh_admin() returns boolean
language sql stable security definer set search_path = '' as
$$ select coalesce((select admin from public.perfis where id = auth.uid()), false) $$;

-- Duração mínima em dias: HCSP = 2; HCSA = 1 (dia completo); outros temas = 1.
create function public.dias_minimos(tema text) returns int
language sql stable security definer set search_path = '' as
$$ select case when (select tipo from public.temas where id = tema) = 'HCSP' then 2 else 1 end $$;

create function public.novo_usuario() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.perfis (id, nome, empresa, telefone, cidade, email)
  values (new.id,
    coalesce(new.raw_user_meta_data->>'nome',''),
    coalesce(new.raw_user_meta_data->>'empresa',''),
    coalesce(new.raw_user_meta_data->>'telefone',''),
    coalesce(new.raw_user_meta_data->>'cidade',''),
    coalesce(new.email,''));
  return new;
end $$;

create trigger ao_criar_usuario after insert on auth.users
  for each row execute function public.novo_usuario();

-- Regras de turma, validadas no banco (não dá para burlar pelo navegador).
create function public.validar_solicitacao() returns trigger
language plpgsql security definer set search_path = '' as $$
declare t public.temas;
begin
  new.status := 'pendente';
  new.data_confirmada := null;
  new.dias := public.dias_minimos(new.tema_id);
  new.resposta := '';
  new.criado_em := now();
  if new.data_desejada < (now() at time zone 'America/Cuiaba')::date then
    raise exception 'A data desejada não pode estar no passado.';
  end if;
  if exists (select 1 from public.solicitacoes s where s.status = 'aprovada'
      and new.data_desejada <= s.data_confirmada + s.dias
      and s.data_confirmada <= new.data_desejada + new.dias) then
    raise exception 'Data indisponível: há treinamento ou deslocamento. Escolha outra.';
  end if;
  if new.tema_id is null then
    if length(trim(coalesce(new.tema_outro,''))) < 3 then
      raise exception 'Informe qual treinamento você precisa.';
    end if;
  else
    select * into t from public.temas where id = new.tema_id and ativo;
    if not found then raise exception 'Tema indisponível.'; end if;
    new.tema_outro := null;
    if t.tipo = 'HCSA' and new.quantidade < 10 then
      raise exception 'Turmas HCSA exigem no mínimo 10 participantes garantidos.';
    end if;
    if t.tipo = 'HCSA' and new.modalidade <> 'presencial' then
      raise exception 'Treinamentos HCSA são somente presenciais.';
    end if;
  end if;
  return new;
end $$;

create trigger antes_de_inserir before insert on public.solicitacoes
  for each row execute function public.validar_solicitacao();

create function public.validar_aprovacao() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.status = 'aprovada' and new.dias < public.dias_minimos(new.tema_id) then
    raise exception 'Duração abaixo do mínimo: este treinamento exige % dias.', public.dias_minimos(new.tema_id);
  end if;
  return new;
end $$;

create trigger antes_de_atualizar before update on public.solicitacoes
  for each row execute function public.validar_aprovacao();

alter table public.perfis enable row level security;
alter table public.temas enable row level security;
alter table public.solicitacoes enable row level security;

create policy perfis_ler on public.perfis for select to authenticated
  using (id = auth.uid() or public.eh_admin());

create policy temas_ler on public.temas for select to authenticated using (true);
create policy temas_admin on public.temas for update to authenticated
  using (public.eh_admin()) with check (public.eh_admin());

create policy sol_ler on public.solicitacoes for select to authenticated
  using (cliente_id = auth.uid() or public.eh_admin());
create policy sol_criar on public.solicitacoes for insert to authenticated
  with check (cliente_id = auth.uid());
create policy sol_admin on public.solicitacoes for update to authenticated
  using (public.eh_admin()) with check (public.eh_admin());
create policy sol_cancelar on public.solicitacoes for update to authenticated
  using (cliente_id = auth.uid() and status = 'pendente')
  with check (cliente_id = auth.uid() and status = 'cancelada');

revoke all on public.perfis, public.temas, public.solicitacoes from anon, authenticated;
grant select on public.perfis, public.temas, public.solicitacoes to authenticated;
grant insert on public.solicitacoes to authenticated;
grant update (status, data_confirmada, dias, resposta) on public.solicitacoes to authenticated;
grant update (ativo, pendente) on public.temas to authenticated;

-- Clientes veem as datas travadas, sem ver de quem.
create function public.datas_ocupadas() returns table (data date, tipo text)
language sql stable security definer set search_path = '' as $$
  select s.data_confirmada + i,
         case when bool_or(i >= 0 and i < s.dias) then 'treinamento' else 'deslocamento' end
  from public.solicitacoes s cross join lateral generate_series(-1, s.dias) i
  where s.status = 'aprovada'
  group by 1
$$;
revoke execute on function public.datas_ocupadas() from public, anon;
grant execute on function public.datas_ocupadas() to authenticated;

-- Funções internas não ficam expostas a visitantes sem login.
revoke execute on function public.eh_admin(), public.dias_minimos(text),
  public.novo_usuario(), public.validar_solicitacao(), public.validar_aprovacao()
  from public, anon, authenticated;
grant execute on function public.eh_admin() to authenticated;

insert into public.temas (id, nome, tipo, pendente) values
 ('cctv','HCSA-CCTV','HCSA',false),
 ('acs','HCSA-Access Control','HCSA',false),
 ('vdp','HCSA-Video Intercom','HCSA',false),
 ('alarm','HCSA-Alarm','HCSA',false),
 ('vms','HCSA-VMS','HCSA',false),
 ('vmsop','HCSA-VMS Operators','HCSA',false),
 ('thermal','HCSA-Thermal','HCSA',false),
 ('net','HCSA-Networking','HCSA',false),
 ('saas','HCSA-SaaS','HCSA',false),
 ('smb','HCSA-SMB','HCSA',false),
 ('audio','HCSA-Audio','HCSA',false),
 ('maint','HCSA-Maintenance','HCSA',false),
 ('led','HCSA-LED','HCSA',false),
 ('ifpd','HCSA-IFPD','HCSA',false),
 ('p-cctv','HCSP-CCTV','HCSP',true),
 ('p-retail','HCSP-Retail','HCSP',true);

commit;

-- DEPOIS de criar sua conta pelo site, torne-se administrador (troque o e-mail):
-- update public.perfis set admin = true where email = 'seu@email.com';
