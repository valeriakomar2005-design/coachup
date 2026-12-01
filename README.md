# CoachUp — Personal Trainers e Fitness

Aplicação web que liga clientes a personal trainers e outros profissionais de fitness e saúde (nutricionistas, fisioterapeutas), com sessões presenciais e treino online para todo o país.

## Como abrir

É uma página única (`index.html`), sem servidor nem instalação. Abre o ficheiro no navegador ou publica-o com o GitHub Pages:

1. No repositório, vai a **Settings → Pages**.
2. Em **Source**, escolhe **Deploy from a branch**, ramo `main`, pasta `/ (root)`.
3. O site fica disponível em `https://<utilizador>.github.io/<repositório>/`.

## Notas

- As contas e os dados ficam guardados no navegador de cada pessoa (`localStorage`). Não há base de dados partilhada.
- A área de administração abre em `#developer`. A primeira conta de administrador é criada nesse ecrã, com palavra-passe forte.
- As funções de IA (perguntas personalizadas e análise de compatibilidade) só funcionam dentro do Claude. Fora dele ficam escondidas e o resto da app funciona normalmente.
