# Testes da base de dados

15 testes automáticos às regras de segurança de `../schema.sql`, para correr numa base PostgreSQL **local e vazia** (nunca no projeto real do Supabase):

    psql -f 01-simular-supabase.sql -f ../schema.sql
    psql -f 02-testes.sql

O primeiro ficheiro imita as partes do Supabase (contas, ficheiros) que não existem num PostgreSQL normal. O resultado final mostra cada teste com PASSOU ou FALHOU.
