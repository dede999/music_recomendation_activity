# Sistema de Recomendação de Músicas com Neo4j

Projeto desenvolvido para o desafio **Criando um Algoritmo de Recomendação de Músicas Com Base em Grafos** (DIO), utilizando **Neo4j AuraDB** e **Cypher** para modelar usuários, faixas, artistas, gêneros, álbuns e playlists e gerar recomendações personalizadas.

---

## Por que usar Banco de Dados em Grafos?

Em bancos relacionais (SQL), recomendações baseadas em múltiplos saltos (*usuário → curtiu faixa ← outro usuário → ouviu/curtiu outra faixa → artista → gênero → playlist*) exigem vários `JOIN`s pesados que degradam conforme a base cresce.

Com **Grafos (Neo4j)**:

- Cada interação (`LISTENED`, `LIKED`, `FOLLOWS`, `CONTAINS`) é uma aresta com propriedades reais (`playCount`, `skipRate`, `rating`, `since`).
- A travessia de recomendações colaborativas, por conteúdo ou por colaborações (`feat`) acontece por **adjacência direta**, mantendo as consultas expressivas e legíveis em Cypher.

---

## Modelo do Grafo (Schema)

Visualização gerada via `CALL db.schema.visualization()` no Neo4j AuraDB:

![Schema do Grafo](docs/visualisation.png)

### Nós (Labels e Propriedades)

| Label | Propriedades |
| :--- | :--- |
| `:User` | `userId`, `name`, `birthDate` (`date`), `country`, `createdAt` |
| `:Track` | `trackId`, `title`, `durationSec`, `releaseYear`, `bpm`, `energy`, `isExplicit` (`boolean`) |
| `:Artist` | `artistId`, `name`, `country` |
| `:Genre` | `name` |
| `:Album` | `albumId`, `title`, `releaseYear`, `albumType` (`album`, `ep`, `single`) |
| `:Playlist` | `playlistId`, `title`, `isPublic` (`boolean`), `createdAt` |

### Relacionamentos

- `(:User)-[:LISTENED {playCount, lastPlayedAt, skipRate}]->(:Track)`
- `(:User)-[:LIKED {likedAt, rating}]->(:Track)`
- `(:User)-[:FOLLOWS {since}]->(:Artist)`
- `(:User)-[:CREATED]->(:Playlist)`
- `(:User)-[:FOLLOWS_PLAYLIST {since}]->(:Playlist)`
- `(:User)-[:SIMILAR_TO {similarity, updatedAt}]->(:User)` *(auto-relacionamento materializado via similaridade de Jaccard para reuso nas consultas)*
- `(:Playlist)-[:CONTAINS {position, addedAt}]->(:Track)`
- `(:Artist)-[:PERFORMED {role}]->(:Track)` (`main` ou `feat`)
- `(:Artist)-[:RELEASED]->(:Album)`
- `(:Album)-[:HAS_TRACK {trackNumber}]->(:Track)`
- `(:Track)-[:IN_GENRE]->(:Genre)`

---

## Estrutura do Repositório

```text
.
├── data/                         # 16 CSVs (700 nós e 6.842 relacionamentos)
├── docs/
│   └── consultas_sugeridas.md    # Catálogo e checklist de consultas
├── queries/
│   ├── 01_constraints.cypher     # Constraints de unicidade e índices
│   ├── 02_load_data.cypher       # Carga completa via LOAD CSV (URLs raw do GitHub)
│   └── recommendation.cypher     # Queries de recomendação e exploração
└── visualisation.png             # Diagrama do schema exportado do AuraDB
```

### Resumo do Dataset (`data/`)

- **Nós (700):** `120` usuários (`USR001`–`USR025` menores de 18 anos para validação de trava etária), `350` faixas, `110` álbuns/EPs/singles, `60` playlists, `45` artistas e `15` gêneros.
- **Relacionamentos (6.842):** histórico de reprodução (`3.091`), curtidas (`850`), itens de playlists (`731`), artistas seguidos (`609`), gênero por faixa (`478`), participações `main`/`feat` (`432`), faixas por álbum (`350`), playlists seguidas (`131`), lançamentos (`110`) e playlists criadas (`60`).

---

## Como Executar no Neo4j AuraDB

1. **Criar Constraints e Índices**
   Execute o conteúdo de [`queries/01_constraints.cypher`](queries/01_constraints.cypher) na aba **Query** do AuraDB.
2. **Carregar os Dados (`LOAD CSV`)**
   Execute [`queries/02_load_data.cypher`](queries/02_load_data.cypher). Como o AuraDB roda na nuvem sem acesso a `file:///`, os scripts apontam diretamente para as URLs `raw.githubusercontent.com` deste repositório e já convertem tipos (`toInteger`, `toFloat`, `date`, `datetime` e `boolean`).
3. **Validar a Carga**

   ```cypher
   MATCH (n)
   RETURN labels(n) AS label, count(n) AS total;
   ```

4. **Rodar as Recomendações**
   Defina o parâmetro do usuário alvo na aba Query e execute as consultas de [`queries/recommendation.cypher`](queries/recommendation.cypher):

   ```cypher
   :param user_id => 'USR050';
   ```

   *(Para testar a trava de conteúdo explícito para menores de 18 anos, teste com `'USR005'`.)*

---

## Estratégias de Recomendação Exploradas

- **Filtragem Colaborativa Simples:** recomenda faixas curtidas por outros usuários com gostos em comum, excluindo o que o usuário alvo já ouviu/curtiu.
- **Filtragem Colaborativa Ponderada:** combina sinais de `LIKED` (`rating`) e `LISTENED` (`playCount` e `1 - skipRate`).
- **Similaridade de Jaccard ("Gêmeos Musicais"):** mede a interseção sobre a união das faixas curtidas (`|A ∩ B| / |A ∪ B|`) para evitar viés de usuários que curtem tudo.
- **Recomendação Baseada em Conteúdo (Áudio + Gênero):** usa média e desvio padrão (`avg` e `stdev` com piso mínimo) de `bpm` e `energy` por gênero para ranquear faixas inéditas por distância normalizada (*z-score*).
- **Trava Etária Dinâmica:** calcula a idade em tempo de execução via `duration.between(u.birthDate, date()).years < 18` para bloquear faixas com `isExplicit = true` para menores.

---

## Troubleshooting e Lições Aprendidas

- **Botão "Import" da aba Query vs. Data Importer no AuraDB:** o botão de importar dentro da aba *Query* espera CSV de queries salvas (`query, id, parentId, isFolder`), não dados do grafo. A carga de dados deve ser feita pelo **Data Importer** ou via **`LOAD CSV` com URL pública HTTPS**.
- **Propriedades `null` após importação manual:** diferenças de maiúsculas/minúsculas (*case-sensitivity*) ou colunas não mapeadas no Data Importer deixam o schema visível na UI mas retornam `null` nas queries. Migrar para `LOAD CSV` versionado em `.cypher` resolveu o problema de forma reproduzível.
- **Ordem de argumentos em `duration.between(birthDate, date())`:** inverter para `(date(), birthDate)` gera duração negativa, fazendo `< 18` bloquear também usuários adultos.
- **`duration({seconds: ...}).seconds` vs `.secondsOfMinute`:** `.seconds` retorna o total absoluto de segundos; para formatar `m:ss`, o correto é `.secondsOfMinute` (ou `% 60`).
- **Desvio padrão `0` quando há apenas 1 faixa no gênero:** aplicar um piso mínimo com `apoc.coll.max([min_k, stdev(...)])` evita divisão por zero no cálculo da distância normalizada.
