# CoachUp — Personal Trainers e Fitness

Aplicação web que liga clientes a personal trainers e outros profissionais de fitness e saúde (nutricionistas, fisioterapeutas), com sessões presenciais e treino online para todo o país.

## Como abrir

É uma página única (`index.html`), sem servidor nem instalação. Abre o ficheiro no navegador ou publica-o com o GitHub Pages:

1. No repositório, vai a **Settings → Pages**.
2. Em **Source**, escolhe **Deploy from a branch**, ramo `main`, pasta `/ (root)`.
3. O site fica disponível em `https://<utilizador>.github.io/<repositório>/`.

## Notas

- As contas e os dados ficam guardados no navegador de cada pessoa (`localStorage`). Não há base de dados partilhada.
- A administração é um site à parte, em `admin/` (por exemplo `https://valeriakomar2005-design.github.io/coachup/admin/`). O site público já não tem entrada para a administração.
- Os dois sites usam o mesmo código: `admin/index.html` é gerado a partir de `index.html` com `python3 scripts/build-admin.py`. Corre-o sempre que mudares `index.html`.
- A conta de administração da plataforma (`varimahe@umaia.pt`) já vem incluída e funciona em qualquer navegador, por isso não há ecrã de configuração inicial. A palavra-passe não está no código (só o seu hash) e é partilhada pelos membros do grupo. A conta de avaliação do projeto (`avaliacao@coachup.pt`) continua a existir.
- As funções de IA (perguntas personalizadas e análise de compatibilidade) só funcionam dentro do Claude. Fora dele ficam escondidas e o resto da app funciona normalmente.

## Base de dados (Supabase)

O ficheiro `supabase/schema.sql` cria a base de dados completa: perfis, profissionais, serviços, marcações, mensagens, avaliações, favoritos, notificações, comunidade, denúncias, patrocínios e registo da administração, com regras de segurança (RLS) em todas as tabelas.

1. Cria um projeto em supabase.com, na região **Europe (Frankfurt)**.
2. Abre **SQL Editor**, cola o conteúdo de `supabase/schema.sql` e carrega em **Run**.

Os dados de saúde ficam numa tabela à parte: só o próprio cliente os vê, e um profissional só depois de aceitar uma marcação com esse cliente e com consentimento dado.
