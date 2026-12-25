create or replace trigger trg_valide_inscription
before insert or update on inscription
for each row
declare
  v_debut atelier.debut%type;
begin
  begin
    select debut into v_debut
    from atelier
    where id_atelier = :new.id_atelier;
  exception
    when no_data_found then
      raise_application_error(-20001, 'Atelier inexistant');
  end;

  if :new.date_inscription > v_debut then
    raise_application_error(-20002, 'Date d inscription posterieure au debut de l atelier');
  end if;
end;
/
