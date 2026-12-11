# Como ligar o ranking online

O jogo já tem a tela de ranking (Hoje, Semana, Mês e Ano) e o login por e-mail e senha,
Google e Facebook. Falta criar as contas e colar as chaves. Enquanto isso não for feito,
o jogo funciona normal e o botão da taça avisa que o ranking ainda não foi configurado.

Tudo cabe no plano grátis do Firebase (Spark): não precisa cadastrar cartão.

## 1. Criar o projeto no Firebase (uns 5 minutos)

1. Entre em <https://console.firebase.google.com> com sua conta Google e clique em **Criar projeto**
   (por exemplo `dedetiza`). O Google Analytics pode ficar desligado.
2. Na tela inicial do projeto, clique no ícone **Web** (`</>`), dê um apelido (`site`) e
   **não** marque Firebase Hosting. Clique em **Registrar app**.
3. Aparece um bloco `const firebaseConfig = { ... }`. Copie `apiKey`, `authDomain`,
   `projectId` e `appId` para [`web/firebase-config.js`](../web/firebase-config.js).
   Esses valores não são segredo (ficam visíveis no site de qualquer jeito); quem protege
   os dados são as regras do passo 3.

## 2. Ligar as formas de entrar

No menu **Criação > Authentication**, clique em **Vamos começar** e depois na aba **Método de login**.

- **E-mail/senha:** clique, ative a primeira opção e salve.
- **Google:** clique, ative, escolha seu e-mail de suporte e salve.
- **Facebook:** veja o passo 4 (precisa de um app no Facebook).

Na aba **Configurações > Domínios autorizados**, clique em **Adicionar domínio** e coloque
`danielcordeirofaria.github.io` (o endereço do jogo no GitHub Pages).

## 3. Criar o banco e publicar as regras

1. Menu **Criação > Firestore Database > Criar banco de dados**. Local: `southamerica-east1`
   (São Paulo). Comece no **modo de produção**.
2. Aba **Regras**: apague o que estiver lá, cole todo o conteúdo de
   [`firestore.rules`](firestore.rules) e clique em **Publicar**.
3. Aba **Índices > Composto > Criar índice**, dois índices, ambos com ID da coleção
   `pontos` e escopo **Coleção**:
   - `horde` **Decrescente**, `time` **Crescente**
   - `horde` **Crescente**, `time` **Crescente**

   (Se preferir a linha de comando: `npm install -g firebase-tools`, `firebase login` e,
   na pasta do repositório, `firebase deploy --only firestore --project SEU-PROJETO`.
   Isso publica as regras e os índices de uma vez.)

## 4. Facebook (uns 15 minutos)

1. Entre em <https://developers.facebook.com/apps> e clique em **Criar app**.
   Caso de uso: **Autenticar e solicitar dados de usuários com o Login do Facebook**.
2. No painel do app, em **Configurações do app > Básico**, copie o **ID do app** e a
   **Chave secreta do app**. Preencha também:
   - **URL da Política de Privacidade:** `https://danielcordeirofaria.github.io/arena-hordas/privacidade.html`
   - **Exclusão de dados do usuário:** "URL de instruções" com o mesmo endereço.
   - Antes, troque `[contato do jogo]` em [`web/privacidade.html`](../web/privacidade.html)
     pelo e-mail ou link de contato que você quer mostrar.
3. No Firebase, em **Authentication > Método de login > Facebook**: ative, cole o ID e a
   chave secreta, e copie o **URI de redirecionamento OAuth** que aparece embaixo
   (algo como `https://SEU-PROJETO.firebaseapp.com/__/auth/handler`). Salve.
4. De volta ao Facebook, em **Login do Facebook > Configurações**, cole esse endereço em
   **URIs de redirecionamento do OAuth válidos** e salve.
5. Publique o app (chave **Modo do app: Ao vivo** no topo). Em modo de desenvolvimento só
   você e quem você adicionar como testador conseguem entrar.

Se quiser lançar sem Facebook por enquanto, mude `facebook: true` para `false` em
`web/firebase-config.js`, e o botão some.

## 5. Publicar

Faça o merge na `main`. O workflow do GitHub Pages copia a pasta `web/` para o site junto
com o jogo. Abra o jogo, toque na taça no canto de cima à direita e teste os três logins.

## Como funciona

- **Onde fica:** `ranking/{período}/pontos/{id da conta}`, um documento por pessoa e
  período, com a melhor partida (horda mais alta, e no empate o menor tempo), igual ao
  recorde do jogo. O jogo manda toda partida terminada; o ranking só troca se ela for melhor.
- **Períodos** pelo horário de Brasília: o dia vira à meia-noite, a semana na segunda,
  o mês no dia 1 e o ano em 1º de janeiro. Cada período começa vazio.
- **Nome no ranking:** o nome da conta Google ou Facebook, ou o que a pessoa escreveu no
  cadastro. Dá para trocar em "Trocar nome" (vale a partir da próxima partida).
- **Sem login:** a partida fica guardada por 30 minutos; se a pessoa entrar nesse tempo,
  ela vai para o ranking.
- **A vida ganha com anúncio vale** (decisão de design).

### Proteção contra ponto falso (básica)

As regras do Firestore recusam:

- gravar sem login, ou no documento de outra pessoa;
- nome diferente do nome da conta;
- período que não seja o atual pela hora do servidor (não dá para gravar ontem nem amanhã);
- data escolhida pelo aparelho, campos a mais, horda fora de 1 a 500;
- tempo impossível: cada horda leva pelo menos uns 4,4 s só de intervalo e troca de arena,
  então chegar na horda H exige no mínimo (H-1) x 4 segundos;
- trocar um resultado por outro pior, e apagar.

Isso barra o grosso das trapaças fáceis, mas quem souber programar ainda consegue mandar
um resultado inventado que pareça possível. Os próximos degraus, se o ranking crescer:

1. **App Check** (Firebase > App Check, com reCAPTCHA Enterprise): só o site do jogo
   consegue gravar. É grátis até 10 mil verificações por mês.
2. **Replay conferido no servidor:** a simulação já é determinística (mesma seed e mesmos
   toques geram a mesma partida). O jogo pode mandar os toques e uma Cloud Function
   reproduz a partida antes de aceitar. Exige o plano Blaze (pago por uso) e o Godot
   rodando no servidor.

### Custos

No plano grátis o Firestore permite 50 mil leituras e 20 mil gravações por dia. Abrir o
ranking lê até 53 documentos, e cada partida faz de 4 a 8 operações. Dá para uns 900
aberturas de ranking por dia sem pagar nada.

## Testes

```
cd firebase
npm install
npm test        # sobe o emulador do Firestore e testa as regras (precisa de Java)
```

Para testar o login no computador sem tocar no projeto de verdade: rode
`npx firebase emulators:start --only auth,firestore --project demo-arena --config ../firebase.json`
dentro de `firebase/`, exporte o jogo para `build/web`, copie `web/*` para lá, sirva a
pasta por HTTP e abra `http://localhost:8000/?emulador`.
