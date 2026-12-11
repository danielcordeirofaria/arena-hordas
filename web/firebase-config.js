// Configuração do Firebase para o ranking online.
//
// Cole aqui os valores do app web do seu projeto no Firebase:
// Console do Firebase > Configurações do projeto (engrenagem) > Geral > Seus apps > app Web > "Configuração do SDK".
// Esses valores não são segredo: ficam visíveis no site de qualquer jeito. Quem protege os dados
// são as regras em firebase/firestore.rules.
//
// Enquanto apiKey estiver vazio, o jogo funciona normal e o botão de ranking avisa que ele
// ainda não foi configurado.
export const firebaseConfig = {
  apiKey: "",
  authDomain: "",
  projectId: "",
  appId: "",
};

// Formas de entrar que aparecem na tela. Desligue a que ainda não estiver ativa no
// Firebase (Authentication > Método de login), para o botão não aparecer.
export const loginOptions = {
  email: true,
  google: true,
  facebook: true,
};
