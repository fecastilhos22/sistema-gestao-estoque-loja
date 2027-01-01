alter table itens_venda add column if not exists custo_unitario numeric(10,2);
update itens_venda i set custo_unitario = p.custo
from produtos p
where p.id = i.produto_id and i.custo_unitario is null;
