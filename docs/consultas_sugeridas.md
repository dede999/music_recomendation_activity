# Catálogo de Consultas Sugeridas (Cypher)

Roteiro completo de consultas para implementar, testar no Neo4j AuraDB e documentar no repositório do desafio.

> **Referência rápida do Schema:**
> - **Nós:** `:User` (`userId`, `name`, `birthDate`, `country`, `createdAt`), `:Track` (`trackId`, `title`, `durationSec`, `releaseYear`, `bpm`, `energy`, `isExplicit`), `:Artist` (`artistId`, `name`, `country`), `:Genre` (`name`), `:Album` (`albumId`, `title`, `releaseYear`, `albumType`), `:Playlist` (`playlistId`, `title`, `isPublic`, `createdAt`)
> - **Relacionamentos:** `LISTENED` (`playCount`, `lastPlayedAt`, `skipRate`), `LIKED` (`likedAt`, `rating`), `FOLLOWS` (`since`), `CREATED`, `FOLLOWS_PLAYLIST` (`since`), `CONTAINS` (`position`, `addedAt`), `PERFORMED` (`role`: `main`/`feat`), `RELEASED`, `HAS_TRACK` (`trackNumber`), `IN_GENRE`

---

## 1. Setup, Schema e Auditoria do Grafo

- [ ] **Criação de Constraints e Índices**
  - **Objetivo:** Garantir unicidade de IDs e acelerar buscas (`userId`, `trackId`, `artistId`, `albumId`, `playlistId`, `Genre.name`).
- [ ] **Visualização do Schema**
  - **Objetivo:** Gerar o diagrama oficial do grafo (`CALL db.schema.visualization()`) para incluir no `README.md`.
- [ ] **Raio-X da Base**
  - **Objetivo:** Contar total de nós por Label e total de relacionamentos por Tipo para validar a carga dos CSVs.
- [ ] **Checagem de Integridade**
  - **Objetivo:** Verificar se existe alguma `:Track` órfã (sem `:Genre`, sem `:Album` ou sem `:Artist`).

---

## 2. Motor de Recomendação Personalizada

- [x] **Filtragem Colaborativa Simples** (line 4)
  - **Objetivo:** Recomendar faixas curtidas por outros usuários que também curtiram as mesmas músicas que o usuário alvo (excluindo o que ele já ouviu/curtiu).
  - **Envolve:** `(:User)-[:LIKED]->(:Track)<-[:LIKED]-(:User)-[:LIKED]->(:Track)`
- [x] **Filtragem Colaborativa Ponderada (Score Real)** (line 47)
  - **Objetivo:** Ranquear recomendações combinando `playCount`, `rating` (`LIKED`) e penalizando `skipRate` alto (`LISTENED`).
  - **Envolve:** `LISTENED` (`playCount`, `skipRate`), `LIKED` (`rating`)
- [x] **Similaridade de Usuários ("Gêmeos Musicais")** (line 76)
  - **Objetivo:** Encontrar os Top 5 usuários com maior sobreposição (Jaccard / contagem em comum) de faixas curtidas e ouvidas, e recomendar o que eles mais escutam.
  - **Envolve:** `(:User)-[:LIKED|LISTENED]->(:Track)`
- [x] **Recomendação Baseada em Conteúdo (Áudio + Gênero)**
  - **Objetivo:** Calcular a média de `bpm` e `energy` das faixas curtidas pelo usuário e sugerir faixas inéditas no mesmo gênero e faixa de andamento/energia próxima.
  - **Envolve:** `Track.bpm`, `Track.energy`, `IN_GENRE`
- [x] **Recomendação Híbrida**
  - **Objetivo:** Unir sinais de usuários similares + artistas seguidos (`FOLLOWS`) + gêneros favoritos em um único ranking ponderado.
  - **Envolve:** `LIKED`, `LISTENED`, `FOLLOWS`, `PERFORMED`, `IN_GENRE`
- [x] **Descoberta por `feat` (Ponte entre Artistas)**
  - **Objetivo:** A partir de artistas que o usuário segue ou ouve muito, recomendar faixas de artistas parceiros que participaram via `PERFORMED {role: 'feat'}`.
  - **Envolve:** `FOLLOWS`, `PERFORMED {role}`
- [x] **Recomendação via Playlists Públicas** (line 157)
  - **Objetivo:** Encontrar playlists públicas (`isPublic = true`) que contenham várias músicas curtidas pelo usuário e sugerir as demais faixas dessas playlists.
  - **Envolve:** `Playlist.isPublic`, `CONTAINS`, `LIKED`
- [x] **Recomendação de Novos Artistas (`FOLLOWS`)** (line 170)
  - **Objetivo:** Sugerir artistas que o usuário ainda não segue, mas cujas faixas aparecem no seu histórico ou no de usuários parecidos.
  - **Envolve:** `FOLLOWS`, `PERFORMED`, `LISTENED`, `LIKED`
- [x] **Recomendação de Álbuns Completos**
  - **Objetivo:** Identificar álbuns onde o usuário já curtiu 1 ou 2 faixas e sugerir o álbum completo para ele explorar as outras faixas.
  - **Envolve:** `Album`, `HAS_TRACK`, `LIKED`, `LISTENED`

---

## 3. Trava Etária e Regras de Segurança (Compliance)

- [ ] **Trava Dinâmica de Conteúdo Explícito**
  - **Objetivo:** Filtrar recomendações calculando a idade pelo `birthDate` (`duration.between(u.birthDate, date()).years < 18`) e bloqueando faixas com `isExplicit = true`.
  - **Envolve:** `User.birthDate`, `Track.isExplicit`
- [ ] **Comparativo A/B (Menor vs. Adulto)**
  - **Objetivo:** Rodar a mesma query de recomendação para um usuário menor (ex: `USR005`) e um adulto (ex: `USR050`) para comprovar visualmente que a trava bloqueia explícitas só para o menor.
  - **Envolve:** `User.userId`, `User.birthDate`, `Track.isExplicit`
- [ ] **Auditoria de Exposição**
  - **Objetivo:** Verificar se algum usuário menor de 18 anos possui registro histórico de `LISTENED` ou `LIKED` em faixas com `isExplicit = true`.
  - **Envolve:** `User.birthDate`, `LISTENED`, `LIKED`, `Track.isExplicit`
- [ ] **Modo Família / Clean**
  - **Objetivo:** Gerar recomendações forçando `isExplicit = false` independentemente da idade do usuário.
  - **Envolve:** `Track.isExplicit`

---

## 4. Recomendações Contextuais ("Modos" e Rádio)

- [ ] **Rádio da Faixa (*Seed Track*)**
  - **Objetivo:** Dada uma música específica, recomendar as 10 mais parecidas combinando mesmo gênero, `bpm`/`energy` próximos e co-ocorrência no histórico de outros usuários.
  - **Envolve:** `IN_GENRE`, `Track.bpm`, `Track.energy`, `LISTENED`
- [ ] **Modo Treino / Corrida**
  - **Objetivo:** Sugerir faixas inéditas para o usuário com `bpm >= 125` e `energy >= 0.75`.
  - **Envolve:** `Track.bpm`, `Track.energy`, `LISTENED`
- [ ] **Modo Foco / Estudo**
  - **Objetivo:** Sugerir faixas inéditas com `bpm <= 95`, `energy <= 0.45` e `isExplicit = false`.
  - **Envolve:** `Track.bpm`, `Track.energy`, `Track.isExplicit`
- [ ] **Modo Nostalgia / Era**
  - **Objetivo:** Recomendar faixas filtradas por janela de `releaseYear` (ex: lançadas antes de 2018).
  - **Envolve:** `Track.releaseYear`

---

## 5. Analytics e Perguntas de Negócio (Insights)

- [ ] **Top Hits Globais e por País (`country`)**
  - **Objetivo:** Listar as faixas com maior soma de `playCount` e melhor `rating` médio, no geral e segmentado por país do usuário.
  - **Envolve:** `User.country`, `LISTENED.playCount`, `LIKED.rating`
- [ ] **Joias Escondidas (*Hidden Gems*)**
  - **Objetivo:** Encontrar faixas com ótimo `rating` médio (`>= 4.5`) e baixo `skipRate` (`< 0.15`), mas com poucos ouvintes únicos ainda.
  - **Envolve:** `LIKED.rating`, `LISTENED.skipRate`
- [ ] **Falsos Hits (*High Skip*)**
  - **Objetivo:** Identificar faixas com muitas reproduções, mas com `skipRate` médio alto (usuários começam a ouvir e pulam).
  - **Envolve:** `LISTENED.playCount`, `LISTENED.skipRate`
- [ ] **Preferência de Gênero por Faixa Etária**
  - **Objetivo:** Comparar os gêneros mais ouvidos entre menores (< 18 anos), jovens adultos (18–30) e 30+.
  - **Envolve:** `User.birthDate`, `LISTENED`, `IN_GENRE`
- [ ] **Artistas Mais Conectados (Pontes de `feat`)**
  - **Objetivo:** Ranquear artistas que mais fazem colaborações (`role = 'feat'`) e que conectam o maior número de gêneros distintos.
  - **Envolve:** `PERFORMED {role}`, `IN_GENRE`
- [ ] **Top Curadores de Playlists**
  - **Objetivo:** Identificar usuários cujas playlists públicas acumulam mais seguidores (`FOLLOWS_PLAYLIST`).
  - **Envolve:** `CREATED`, `Playlist.isPublic`, `FOLLOWS_PLAYLIST`

---

## 6. Exploração Visual no Grafo (Ideal para Prints)

- [ ] **Ecossistema de 1 Usuário**
  - **Objetivo:** Retornar o subgrafo completo de um usuário (artistas seguidos, playlists criadas, faixas curtidas e gêneros conectados) para visualização no Neo4j Browser / Explore.
  - **Envolve:** `User`, `FOLLOWS`, `CREATED`, `LIKED`, `IN_GENRE`
- [ ] **Caminho Mais Curto (`shortestPath`)**
  - **Objetivo:** Descobrir como dois usuários de países diferentes (ou dois artistas de gêneros distintos) se conectam no grafo através de faixas, `feat` e playlists.
  - **Envolve:** `shortestPath(...)`
- [ ] **Rede de Colaborações (`feat`)**
  - **Objetivo:** Visualizar apenas os nós `:Artist` conectados entre si através de faixas compartilhadas.
  - **Envolve:** `(:Artist)-[:PERFORMED]->(:Track)<-[:PERFORMED]-(:Artist)`
