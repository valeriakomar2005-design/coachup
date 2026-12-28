# Função `registar` (Supabase Edge Function)

Cria a conta já confirmada (`auth.admin.createUser` com `email_confirm: true`), para os registos funcionarem
mesmo que o envio de emails do Supabase esteja desligado ou avariado. A chave de serviço fica nas variáveis
de ambiente do Supabase e nunca vai para o site.

- Endereço: `https://pkbrquwuxwdaowhxurgw.supabase.co/functions/v1/registar` (POST, JSON `{ email, password, name, role }`)
- Só cria contas de cliente ou profissional (nunca de administração); limite de 6 registos por 10 minutos por IP.
- A app usa-a em `Cloud.createAccount`; se a função não existir, volta ao registo normal do Supabase.
- O código instalado está no painel do Supabase em **Edge Functions → registar**.
