create or replace procedure inscrire_naif (
  p_id_membre  in inscription.id_membre%type,
  p_id_atelier in inscription.id_atelier%type,
  p_nb_places  in inscription.nb_places%type
) is
  v_capacite  atelier.capacite%type;
  v_prix      atelier.prix_unitaire%type;
  v_deja_pris number;
begin
  select capacite, prix_unitaire
    into v_capacite, v_prix
    from atelier
   where id_atelier = p_id_atelier;

  select nvl(sum(nb_places), 0)
    into v_deja_pris
    from inscription
   where id_atelier = p_id_atelier
     and statut = 'CONFIRMEE';

  if v_deja_pris + p_nb_places > v_capacite then
    raise_application_error(-20020, 'Complet');
  end if;

  dbms_session.sleep(10);

  insert into inscription (
    id_inscription, id_membre, id_atelier, date_inscription,
    nb_places, montant, statut, id_groupe
  ) values (
    seq_inscription.nextval, p_id_membre, p_id_atelier, sysdate,
    p_nb_places, p_nb_places * v_prix, 'CONFIRMEE', null
  );

  commit;
end;
/

select a.id_atelier, a.capacite, sum(i.nb_places) as places_prises
from atelier a
join inscription i on i.id_atelier = a.id_atelier
where i.statut = 'CONFIRMEE'
group by a.id_atelier, a.capacite
having sum(i.nb_places) > a.capacite
order by places_prises desc;
