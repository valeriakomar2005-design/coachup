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

## Apresentação, app no telemóvel e Google

- **Dados de apresentação:** no painel da administração há um cartão "Dados de apresentação" para carregar 10 profissionais e 19 clientes de exemplo (marcados como "Exemplo", sem fotografias de pessoas nem avaliações) e para os apagar.
- **Instalar como app:** no iPad/iPhone, Safari → Partilhar → "Adicionar ao ecrã principal". Ícones em `icons/`, manifesto em `manifest.webmanifest` (o da administração em `admin/manifest.webmanifest`, gerado pelo `scripts/build-admin.py`).
- **Google:** `robots.txt` e `sitemap.xml` apontam para o endereço principal, https://valeriakomar2005-design.github.io/coachup. A administração não é indexada.

## Base de dados online (Supabase)

A app está ligada ao projeto Supabase `pkbrquwuxwdaowhxurgw` (constante `SUPABASE` no `index.html`; a chave
`sb_publishable_…` é pública). Contas, perfis, fotografias, serviços, marcações, mensagens e notificações ficam
guardados online e aparecem em qualquer aparelho.

Para preparar o projeto (uma vez):

1. **SQL Editor → New query**: colar `supabase/ligacao-app.sql` e carregar em **Run**.
2. **Authentication → Sign In / Providers → Email**: desligar **Confirm email** (o servidor de email do Supabase
   só envia para membros da equipa; sem isto, as contas novas ficam à espera de confirmação).
3. Entrar uma vez no site da administração com a conta do grupo: a conta online é criada nesse momento.
4. **Recuperar palavra-passe:** em Authentication → Emails → SMTP Settings, ligar um servidor de email (ex.: Gmail com
   palavra-passe de app). Em Authentication → URL Configuration, pôr o endereço do site em *Site URL* e em *Redirect URLs*.
   No modelo «Reset Password», incluir `{{ .Token }}` para o email levar o código.

Fotografias: ficam como ficheiros no Storage do Supabase, no espaço **fotos** (uma pasta por conta), e as
tabelas relacionais (contas, profissionais, fotografias, serviços, marcações, avaliações, conversas, mensagens,
notificações, favoritos, publicações, comentários, documentos, patrocínios, denúncias) mostram os dados com colunas,
chaves e ligações no Table Editor e atualizam-se sozinhas — ver `supabase/fotos.sql` e `supabase/tabelas-relacionais.sql`.

Como funciona: cada registo é uma linha da tabela `app_rows`, com regras de segurança (RLS) por linha:
perfis e serviços são públicos; email, saúde, preferências, documentos, marcações, mensagens e notificações
só são vistos pelas pessoas envolvidas e pela administração. Ninguém se pode promover a administrador, reativar
uma conta suspensa ou dar a si próprio o selo de verificado. As regras foram testadas com 17 cenários.

Sem ligação ao Supabase (por exemplo, na pré-visualização do Claude), a app continua a funcionar só nesse navegador.

### Registo de contas e exportação

- As contas novas são criadas pela função `registar` do Supabase (ver `supabase/functions/registar/`), já confirmadas:
  os registos funcionam mesmo que o envio de emails esteja avariado.
- A recuperação da palavra-passe continua a precisar do envio de emails (SMTP) configurado no Supabase.
- Administração → Utilizadores: exportar contas, profissionais e marcações para Excel (CSV).
