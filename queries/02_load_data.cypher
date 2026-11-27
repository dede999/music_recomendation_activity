// =============================================================================
// 02_load_data.cypher
// Carga completa do dataset via LOAD CSV direto do GitHub (ideal para AuraDB).
// Pré-requisito: rodar 01_constraints.cypher antes.
// Ordem obrigatória: 1) Nós  ->  2) Relacionamentos
// =============================================================================

// -----------------------------------------------------------------------------
// PARTE 1: CARGA DOS NÓS
// -----------------------------------------------------------------------------

// 1.1 Gêneros
LOAD CSV WITH HEADERS FROM 'https://raw.githubusercontent.com/dede999/music_recomendation_activity/main/data/genres.csv' AS row
MERGE (g:Genre {name: row.name});

// 1.2 Artistas
LOAD CSV WITH HEADERS FROM 'https://raw.githubusercontent.com/dede999/music_recomendation_activity/main/data/artists.csv' AS row
MERGE (a:Artist {artistId: row.artistId})
SET a.name = row.name,
    a.country = row.country;

// 1.3 Álbuns
LOAD CSV WITH HEADERS FROM 'https://raw.githubusercontent.com/dede999/music_recomendation_activity/main/data/albums.csv' AS row
MERGE (al:Album {albumId: row.albumId})
SET al.title = row.title,
    al.releaseYear = toInteger(row.releaseYear),
    al.albumType = row.albumType;

// 1.4 Faixas (Tracks)
LOAD CSV WITH HEADERS FROM 'https://raw.githubusercontent.com/dede999/music_recomendation_activity/main/data/tracks.csv' AS row
MERGE (t:Track {trackId: row.trackId})
SET t.title = row.title,
    t.durationSec = toInteger(row.durationSec),
    t.releaseYear = toInteger(row.releaseYear),
    t.bpm = toInteger(row.bpm),
    t.energy = toFloat(row.energy),
    t.isExplicit = (row.isExplicit = 'true');

// 1.5 Usuários
LOAD CSV WITH HEADERS FROM 'https://raw.githubusercontent.com/dede999/music_recomendation_activity/main/data/users.csv' AS row
MERGE (u:User {userId: row.userId})
SET u.name = row.name,
    u.birthDate = date(row.birthDate),
    u.country = row.country,
    u.createdAt = date(row.createdAt);

// 1.6 Playlists
LOAD CSV WITH HEADERS FROM 'https://raw.githubusercontent.com/dede999/music_recomendation_activity/main/data/playlists.csv' AS row
MERGE (p:Playlist {playlistId: row.playlistId})
SET p.title = row.title,
    p.isPublic = (row.isPublic = 'true'),
    p.createdAt = date(row.createdAt);

// -----------------------------------------------------------------------------
// PARTE 2: CARGA DOS RELACIONAMENTOS
// -----------------------------------------------------------------------------

// 2.1 Artista -> Álbum
LOAD CSV WITH HEADERS FROM 'https://raw.githubusercontent.com/dede999/music_recomendation_activity/main/data/artist_released_album.csv' AS row
MATCH (a:Artist {artistId: row.artistId})
MATCH (al:Album {albumId: row.albumId})
MERGE (a)-[:RELEASED]->(al);

// 2.2 Álbum -> Faixa
LOAD CSV WITH HEADERS FROM 'https://raw.githubusercontent.com/dede999/music_recomendation_activity/main/data/album_has_track.csv' AS row
MATCH (al:Album {albumId: row.albumId})
MATCH (t:Track {trackId: row.trackId})
MERGE (al)-[r:HAS_TRACK]->(t)
SET r.trackNumber = toInteger(row.trackNumber);

// 2.3 Artista -> Faixa (main / feat)
LOAD CSV WITH HEADERS FROM 'https://raw.githubusercontent.com/dede999/music_recomendation_activity/main/data/artist_performed_track.csv' AS row
MATCH (a:Artist {artistId: row.artistId})
MATCH (t:Track {trackId: row.trackId})
MERGE (a)-[r:PERFORMED {role: row.role}]->(t);

// 2.4 Faixa -> Gênero
LOAD CSV WITH HEADERS FROM 'https://raw.githubusercontent.com/dede999/music_recomendation_activity/main/data/track_in_genre.csv' AS row
MATCH (t:Track {trackId: row.trackId})
MATCH (g:Genre {name: row.genreName})
MERGE (t)-[:IN_GENRE]->(g);

// 2.5 Usuário -> Faixa (LISTENED)
LOAD CSV WITH HEADERS FROM 'https://raw.githubusercontent.com/dede999/music_recomendation_activity/main/data/user_listened_track.csv' AS row
MATCH (u:User {userId: row.userId})
MATCH (t:Track {trackId: row.trackId})
MERGE (u)-[r:LISTENED]->(t)
SET r.playCount = toInteger(row.playCount),
    r.lastPlayedAt = datetime(row.lastPlayedAt),
    r.skipRate = toFloat(row.skipRate);

// 2.6 Usuário -> Faixa (LIKED)
LOAD CSV WITH HEADERS FROM 'https://raw.githubusercontent.com/dede999/music_recomendation_activity/main/data/user_liked_track.csv' AS row
MATCH (u:User {userId: row.userId})
MATCH (t:Track {trackId: row.trackId})
MERGE (u)-[r:LIKED]->(t)
SET r.likedAt = datetime(row.likedAt),
    r.rating = toInteger(row.rating);

// 2.7 Usuário -> Artista (FOLLOWS)
LOAD CSV WITH HEADERS FROM 'https://raw.githubusercontent.com/dede999/music_recomendation_activity/main/data/user_follows_artist.csv' AS row
MATCH (u:User {userId: row.userId})
MATCH (a:Artist {artistId: row.artistId})
MERGE (u)-[r:FOLLOWS]->(a)
SET r.since = date(row.since);

// 2.8 Usuário -> Playlist (CREATED)
LOAD CSV WITH HEADERS FROM 'https://raw.githubusercontent.com/dede999/music_recomendation_activity/main/data/user_created_playlist.csv' AS row
MATCH (u:User {userId: row.userId})
MATCH (p:Playlist {playlistId: row.playlistId})
MERGE (u)-[:CREATED]->(p);

// 2.9 Usuário -> Playlist (FOLLOWS_PLAYLIST)
LOAD CSV WITH HEADERS FROM 'https://raw.githubusercontent.com/dede999/music_recomendation_activity/main/data/user_follows_playlist.csv' AS row
MATCH (u:User {userId: row.userId})
MATCH (p:Playlist {playlistId: row.playlistId})
MERGE (u)-[r:FOLLOWS_PLAYLIST]->(p)
SET r.since = date(row.since);

// 2.10 Playlist -> Faixa (CONTAINS)
LOAD CSV WITH HEADERS FROM 'https://raw.githubusercontent.com/dede999/music_recomendation_activity/main/data/playlist_contains_track.csv' AS row
MATCH (p:Playlist {playlistId: row.playlistId})
MATCH (t:Track {trackId: row.trackId})
MERGE (p)-[r:CONTAINS]->(t)
SET r.position = toInteger(row.position),
    r.addedAt = datetime(row.addedAt);
