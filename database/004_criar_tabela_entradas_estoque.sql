create table if not exists entradas_estoque (
  id bigint generated always as identity primary key,
  produto_id bigint not null references produtos(id),
  quantidade integer not null check (quantidade > 0),
  criado_em timestamptz not null default now()
);

alter table entradas_estoque enable row level security;
