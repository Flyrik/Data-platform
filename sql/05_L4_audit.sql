create table journal_audit (
  id_audit        number generated always as identity primary key,
  table_cible     varchar2(30),
  operation       varchar2(10),
  cle_ligne       varchar2(100),
  ancienne_valeur varchar2(400),
  nouvelle_valeur varchar2(400),
  utilisateur     varchar2(100),
  date_action     timestamp default systimestamp
);

create or replace trigger trg_audit_inscription
after insert or update or delete on inscription
for each row
declare
  v_op varchar2(10);
begin
  if inserting then
    v_op := 'INSERT';
  elsif updating then
    v_op := 'UPDATE';
  else
    v_op := 'DELETE';
  end if;

  insert into journal_audit (
    table_cible, operation, cle_ligne,
    ancienne_valeur, nouvelle_valeur, utilisateur
  ) values (
    'INSCRIPTION',
    v_op,
    to_char(coalesce(:old.id_inscription, :new.id_inscription)),
    case when v_op in ('UPDATE', 'DELETE')
         then :old.statut || ' / ' || to_char(:old.nb_places) end,
    case when v_op in ('INSERT', 'UPDATE')
         then :new.statut || ' / ' || to_char(:new.nb_places) end,
    user
  );
end;
/
