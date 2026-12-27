select id_membre, email, telephone
from club.v_membre_masque
where rownum <= 5;

select id_membre, email, telephone
from club.membre
where rownum <= 5;
