# Agenda de Treinamentos

Clientes se cadastram e solicitam treinamentos; o administrador aprova ou recusa.

## Regras
- HCSA: somente presencial, mínimo de 10 participantes, duração mínima de 1 dia completo.
- HCSP: duração mínima de 2 dias; temas pendentes de confirmação.
- O dia anterior e o posterior a cada treinamento aprovado ficam travados para deslocamento.
- Fora dos HCSA, turmas abaixo de 10 podem ser pedidas (online ou presencial) e são avaliadas.

## Situação
O banco está no projeto Supabase `agenda-treinamentos` e `index.html` já aponta para ele.

Pendências no painel do Supabase:
1. Authentication > URL Configuration: informar o endereço do site.
2. Authentication > SMTP: configurar um servidor de e-mail próprio.
3. Depois do primeiro cadastro, tornar a conta administradora (comando no fim de `banco.sql`).
