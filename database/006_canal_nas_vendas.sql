alter table vendas
  add column if not exists canal text not null default 'loja_fisica'
  check (canal in ('loja_fisica', 'online'));