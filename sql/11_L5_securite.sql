create role lecteur_stats;

create or replace view v_inscription_anon as
select i.id_inscription,
       a.id_mediatheque,
       a.code_categorie,
       i.nb_places,
       i.montant,
       i.statut,
       i.date_inscription
from inscription i
join atelier a on a.id_atelier = i.id_atelier;

create or replace view v_membre_masque as
select id_membre,
       nom,
       substr(prenom, 1, 1) || '***' as prenom,
       regexp_replace(email, '(^.).*(@.*$)', '\1***\2') as email,
       '**********' as telephone,
       ville,
       id_mediatheque
from membre;

grant select on v_inscription_anon to lecteur_stats;
grant select on v_membre_masque to lecteur_stats;

select id_membre, email, telephone
from membre
where email is not null and rownum <= 5;

select id_membre, email, telephone
from v_membre_masque
where email is not null and rownum <= 5;
