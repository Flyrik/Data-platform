create materialized view mv_ca_site
build immediate
refresh complete on demand
as
select m.id_mediatheque,
       m.ville,
       count(*)         as nb_inscriptions,
       sum(i.montant)   as chiffre_affaires,
       sum(i.nb_places) as places_confirmees
from inscription i
join atelier a     on a.id_atelier = i.id_atelier
join mediatheque m on m.id_mediatheque = a.id_mediatheque
where i.statut = 'CONFIRMEE'
group by m.id_mediatheque, m.ville;

select * from mv_ca_site order by chiffre_affaires desc;

begin
  dbms_mview.refresh('MV_CA_SITE');
end;
/
