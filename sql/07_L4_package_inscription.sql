create sequence seq_groupe start with 1 increment by 1 nocache;
create sequence seq_inscription start with 1000000 increment by 1 nocache;

create or replace package pkg_inscription as
  type t_ligne is record (
    id_atelier inscription.id_atelier%type,
    nb_places  inscription.nb_places%type
  );
  type t_panier is table of t_ligne;

  procedure inscrire_groupe (
    p_id_membre in  inscription.id_membre%type,
    p_panier    in  t_panier,
    p_id_groupe out inscription.id_groupe%type
  );
end pkg_inscription;
/

create or replace package body pkg_inscription as

  procedure inscrire_groupe (
    p_id_membre in  inscription.id_membre%type,
    p_panier    in  t_panier,
    p_id_groupe out inscription.id_groupe%type
  ) is
    v_capacite  atelier.capacite%type;
    v_prix      atelier.prix_unitaire%type;
    v_deja_pris number;
  begin
    if p_panier is null or p_panier.count = 0 then
      raise_application_error(-20010, 'Panier vide');
    end if;

    p_id_groupe := 'G' || to_char(seq_groupe.nextval);

    for i in 1 .. p_panier.count loop
      select capacite, prix_unitaire
        into v_capacite, v_prix
        from atelier
       where id_atelier = p_panier(i).id_atelier
         for update;

      select nvl(sum(nb_places), 0)
        into v_deja_pris
        from inscription
       where id_atelier = p_panier(i).id_atelier
         and statut = 'CONFIRMEE';

      if v_deja_pris + p_panier(i).nb_places > v_capacite then
        raise_application_error(
          -20011,
          'Sur-reservation refusee sur atelier ' || p_panier(i).id_atelier);
      end if;

      insert into inscription (
        id_inscription, id_membre, id_atelier, date_inscription,
        nb_places, montant, statut, id_groupe
      ) values (
        seq_inscription.nextval, p_id_membre, p_panier(i).id_atelier, sysdate,
        p_panier(i).nb_places, p_panier(i).nb_places * v_prix, 'CONFIRMEE', p_id_groupe
      );
    end loop;

    commit;
  exception
    when others then
      rollback;
      raise;
  end inscrire_groupe;

end pkg_inscription;
/
