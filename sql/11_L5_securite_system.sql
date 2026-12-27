begin execute immediate 'drop user agent_stats cascade'; exception when others then null; end;
/
begin execute immediate 'drop role lecteur_stats'; exception when others then null; end;
/
create role lecteur_stats;
create user agent_stats identified by agent_stats;
grant create session to agent_stats;
grant lecteur_stats to agent_stats;
