# Agenda de Treinamentos

Clientes se cadastram e solicitam treinamentos; o administrador aprova ou recusa.

## Regras
- HCSA: somente presencial, mínimo de 10 participantes, duração mínima de 1 dia completo.
- HCSP: duração mínima de 2 dias; temas pendentes de confirmação.
- O dia anterior e o posterior a cada treinamento aprovado ficam travados para deslocamento.
- Fora dos HCSA, turmas abaixo de 10 podem ser pedidas (online ou presencial) e são avaliadas.

## Colocar em produção
1. Crie um projeto no Supabase e execute `banco.sql` no SQL Editor.
2. Em `index.html`, preencha `SUPABASE_URL` e `SUPABASE_KEY` (chave publishable/anon, nunca a service_role).
3. No Supabase, em Authentication > URL Configuration, informe o endereço do site.
4. Cadastre-se pelo site e torne sua conta administradora com o comando no fim de `banco.sql`.

Sem a configuração do Supabase, o site abre em modo demonstração: os dados ficam só no navegador.
