set linesize 200
set pagesize 200

begin execute immediate 'drop index idx_inscription_couv'; exception when others then null; end;
/
begin execute immediate 'drop index idx_inscription_date'; exception when others then null; end;
/

select /*+ gather_plan_statistics */ m.ville, count(*) as nb, sum(i.montant) as ca
from inscription i
join atelier a     on a.id_atelier = i.id_atelier
join mediatheque m on m.id_mediatheque = a.id_mediatheque
where i.statut = 'CONFIRMEE'
group by m.ville;
select * from table(dbms_xplan.display_cursor(null, null, 'ALLSTATS LAST'));

select /*+ gather_plan_statistics */ count(*)
from inscription i
where i.date_inscription between date '2026-06-01' and date '2026-06-30';
select * from table(dbms_xplan.display_cursor(null, null, 'ALLSTATS LAST'));

select /*+ gather_plan_statistics */ c.libelle, sum(i.nb_places) as places
from inscription i
join atelier a   on a.id_atelier = i.id_atelier
join categorie c on c.code_categorie = a.code_categorie
where i.statut = 'CONFIRMEE'
group by c.libelle;
select * from table(dbms_xplan.display_cursor(null, null, 'ALLSTATS LAST'));

create index idx_inscription_couv on inscription(statut, id_atelier, nb_places, montant);
create index idx_inscription_date on inscription(date_inscription);

select /*+ gather_plan_statistics */ m.ville, count(*) as nb, sum(i.montant) as ca
from inscription i
join atelier a     on a.id_atelier = i.id_atelier
join mediatheque m on m.id_mediatheque = a.id_mediatheque
where i.statut = 'CONFIRMEE'
group by m.ville;
select * from table(dbms_xplan.display_cursor(null, null, 'ALLSTATS LAST'));

select /*+ gather_plan_statistics */ count(*)
from inscription i
where i.date_inscription between date '2026-06-01' and date '2026-06-30';
select * from table(dbms_xplan.display_cursor(null, null, 'ALLSTATS LAST'));

select /*+ gather_plan_statistics */ c.libelle, sum(i.nb_places) as places
from inscription i
join atelier a   on a.id_atelier = i.id_atelier
join categorie c on c.code_categorie = a.code_categorie
where i.statut = 'CONFIRMEE'
group by c.libelle;
select * from table(dbms_xplan.display_cursor(null, null, 'ALLSTATS LAST'));
