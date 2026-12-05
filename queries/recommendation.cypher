// Recommendadtions
// Presenting songs liked by people that like the same musics the user likes
// Recommendations - Filtragem Colaborativa Simples
MATCH
  (u:User {userId: $user_id})-[:LIKED]->
  (t:Track)<-[:LIKED]-
  (other:User)-[:LIKED]->
  (ot:Track)
WHERE
  other <> u AND
  t <> ot AND
  NOT (u)-[:LIKED|LISTENED]->(ot) AND
  NOT (duration.between(u.birthDate, date()).years < 18 AND
    ot.isExplicit = true)
WITH ot, count(DISTINCT other) AS score, toInteger(ot.durationSec) AS duration
ORDER BY score DESC, ot.releaseYear DESC, ot.energy DESC
LIMIT 10
WITH
  ot,
  score,
  duration / 3600 AS hours,
  (duration % 3600) / 60 AS minutes,
  duration % 60 AS secs
RETURN
  ot.title AS songs,
  score,
  [(ot)<-[:PERFORMED]-(a:Artist) | a.name ] AS artists,
  CASE
    WHEN
      hours > 0
      THEN
        toString(hours) +
        ':' +
        right('0' + toString(minutes), 2) +
        ':' +
        right('0' + toString(secs), 2)
    ELSE toString(minutes) + ':' + right('0' + toString(secs), 2)
  END AS time,
  [(ot)<-[:CONTAINS]-(pl:Playlist) | pl.title ] AS playlists,
  [(ot)<-[:HAS_TRACK]-(al:Album) | al.title ] AS albuns;

MATCH p=()-[l :LISTENED]->() RETURN p, l LIMIT 25;

// MATCH (n) DETACH DELETE n;

// Recommendations - Filtragem Colaborativa Avançada
MATCH
  (u:User { userId: $user_id })-[:LIKED|LISTENED]-> (t: Track) <-[ll :LIKED|LISTENED]- (other: User)-[:LIKED|LISTENED]-> (ot: Track)
WHERE
  NOT (duration.between(u.birthDate, date()).years < 18 AND
    ot.isExplicit = true) AND
  u <> other AND t <> ot AND
  NOT (u)-[:LIKED|LISTENED]->(ot)
WITH ot, toInteger(ot.durationSec) AS duration,
  sum(CASE WHEN type(ll) = 'LIKED' THEN ll.rating WHEN type(ll) = 'LISTENED' THEN (1 - ll.skipRate) * log(ll.playCount) ELSE 0 END) AS score
ORDER BY score DESC, ot.releaseYear DESC, ot.energy DESC
RETURN
  ot.title AS songs,
  round(score, 2) AS score,
  [(ot)<-[:PERFORMED]-(a:Artist) | a.name ] AS artists,
  CASE
    WHEN
      duration / 3600 > 0
      THEN
        toString(duration / 3600) +
        ':' +
        right('0' + toString((duration % 3600) / 60), 2) +
        ':' +
        right('0' + toString(duration % 60), 2)
    ELSE toString((duration % 3600) / 60) + ':' + right('0' + toString(duration % 60), 2)
  END AS time,
  [(ot)<-[:CONTAINS]-(pl:Playlist) | pl.title ] AS playlists,
  [(ot)<-[:HAS_TRACK]-(al:Album) | al.title ] AS albuns;

// Musical twins - Recommendations - Filtragem Colaborativa Avançada
MATCH (u:User { userId: $user_id })-[:LIKED]->(t:Track)<-[:LIKED]-(other:User)
WHERE other <> u
WITH u, other, count(DISTINCT t) AS commonTracks
WITH other, commonTracks,
     COUNT { (u)-[:LIKED]->(:Track) } AS myTracks,
     COUNT { (other)-[:LIKED]->(:Track) } AS otherTracks
WITH other,
     toFloat(commonTracks) / (myTracks + otherTracks - commonTracks) AS similarity
ORDER BY similarity DESC
MERGE (u)-[r:SIMILAR_TO]-(other)
      SET r.similarity = similarity, r.updatedAt = datetime()
RETURN other.userId AS userId, other.name AS name, round(similarity * 100, 2) AS similarity;

// Recommendations based on genre, energy and BPM
MATCH (u :User { userId: $user_id })-[:LIKED]->(t :Track) -[:IN_GENRE]->(g:Genre)
WITH u, g, avg(t.bpm) AS avg_bpm, avg(t.energy) AS avg_energy, apoc.coll.max([stdev(t.bpm), 5]) AS sd_bpm, apoc.coll.max([stdev(t.energy), 0.05]) AS sd_energy
MATCH (ot:Track)-[:IN_GENRE]->(g)
WHERE NOT (u)-[:LIKED|LISTENED]->(ot) AND
      NOT (duration.between(u.birthDate, date()).years < 18 AND ot.isExplicit = true) AND
      abs(ot.bpm - avg_bpm) <= 1.5 * sd_bpm AND
      abs(ot.energy - avg_energy) <= 1.5 * sd_energy
WITH ot, g, duration({ seconds: ot.durationSec }) AS track_time,
    (abs(ot.bpm - avg_bpm)/sd_bpm) + (abs(ot.energy - avg_energy)/sd_energy) AS distance
ORDER BY distance ASC, ot.releaseYear DESC
RETURN ot.title AS song, [(ot)<-[:PERFORMED]-(a:Artist) | a.name ] AS artists,
        g.name AS genre, ot.bpm AS bpm, ot.energy AS energy,
        toString(track_time.minutes) + ':' + right('0' + toString(track_time.secondsOfMinute), 2) AS duration,
        apoc.number.format(distance, '0.000') AS distance;

// Musical twins - Recommendations - Filtragem Colaborativa Avançada
MATCH (u: User { userId: $user_id })
CALL (u) {
  MATCH (u)-[:LIKED]->(t:Track)<-[:LIKED]-(other:User)
  WHERE other <> u
  WITH u, other, count(DISTINCT t) AS commonTracks
  WITH u, other, commonTracks,
      COUNT { (u)-[:LIKED]->(:Track) } AS myTracks,
      COUNT { (other)-[:LIKED]->(:Track) } AS otherTracks
  WITH other,
      toFloat(commonTracks) / (myTracks + otherTracks - commonTracks) AS similarity
  ORDER BY similarity DESC
  MATCH (other)-[l :LIKED|LISTENED]->(t:Track) <-[:PERFORMED]-(a:Artist)
  RETURN t AS track,
    sum(CASE WHEN type(l) = 'LIKED' THEN l.rating WHEN type(l) = 'LISTENED' THEN (1 - l.skipRate) * log(l.playCount) ELSE 0 END) AS score,
    a.name AS artist_name
UNION ALL
  MATCH (u)-[:FOLLOWS]->(a:Artist)-[:PERFORMED]->(t:Track)
  RETURN t AS track, 5.0 AS score, a.name AS artist_name
UNION ALL
  MATCH (u)-[:LIKED]->(t:Track)-[:IN_GENRE]->(g:Genre)
  WITH u, g,
      count(DISTINCT t) AS genre_tracks,
      COUNT { (u)-[:LIKED]->(:Track) } AS total_liked
  WITH u, g,
      (toFloat(genre_tracks) / total_liked) * 5 AS genre_score
  MATCH (a:Artist)-[:PERFORMED]->(rec:Track)-[:IN_GENRE]->(g)
  RETURN rec as track, genre_score AS score, a.name AS artist_name
}
WITH track, sum(score) AS total_score, artist_name, u
WHERE NOT (u)-[:LIKED|LISTENED]->(track) AND NOT (duration.between(u.birthDate, date()).years < 18 AND track.isExplicit = true)
ORDER BY total_score DESC, track.releaseYear DESC LIMIT 25
RETURN track.trackId AS Id, track.title AS song, artist_name AS artist, apoc.number.format(total_score, '0.000') AS total_score;

// Music recomendations based on the user's favorite artists feated performances
MATCH (u: User { userId: $user_id })
CALL (u) {
  MATCH (u)-[:LIKED]->(t:Track)<-[:PERFORMED]-(a:Artist)
  WITH u, a, count(DISTINCT t) AS liked_tracks
  ORDER BY liked_tracks DESC
  LIMIT 25
  RETURN a
UNION ALL
  MATCH (u)-[:FOLLOWS]->(a:Artist)
  RETURN a
}
WITH DISTINCT u, a
MATCH (a)-[:PERFORMED { role: 'feat' }]->(rec:Track)
WHERE NOT (u)-[:LIKED|LISTENED]->(rec) AND NOT (duration.between(u.birthDate, date()).years < 18 AND rec.isExplicit = true)
WITH rec, a, duration({ seconds: rec.durationSec }) AS track_time
RETURN rec.title AS song, [(rec)<-[:PERFORMED]-(main:Artist) | main.name ] AS artists, 
       toString(track_time.minutes) + ':' + right('0' + toString(track_time.secondsOfMinute), 2) AS duration;

// Music recomendations based on the user's favorite playlists
MATCH (u: User { userId: $user_id })-[:LIKED]->(t:Track)<-[:CONTAINS]-(p :Playlist { isPublic: true })
WITH u, p, count(DISTINCT t) AS commonTracks
MATCH (p)-[:CONTAINS]->(rec:Track)
WHERE NOT (u)-[:LIKED|LISTENED]->(rec)
      AND NOT (duration.between(u.birthDate, date()).years < 18 AND rec.isExplicit = true)
WITH rec, p, commonTracks, duration({ seconds: rec.durationSec }) AS track_time
ORDER BY commonTracks DESC, rec.releaseYear DESC
RETURN rec.title AS song, [(rec)<-[:PERFORMED]-(a:Artist) | a.name ] AS artists, p.title AS playlist, commonTracks AS common_tracks,
       toString(track_time.minutes) + ':' + right('0' + toString(track_time.secondsOfMinute), 2) AS duration;

// Artist recommendations based on the user's liked, listened songs and twins followed artists
MATCH (u: User { userId: $user_id })
CALL (u) {
  MATCH (u)-[l :LIKED]->(t:Track)<-[:PERFORMED]-(a:Artist)
  WITH u, a, sum(l.rating) AS score
  ORDER BY score DESC
  RETURN a AS artist, score
UNION ALL
  MATCH (u)-[l :LISTENED]->(t:Track)<-[:PERFORMED]-(a:Artist)
  WITH u, a, sum((1 - l.skipRate) * log(l.playCount)) AS score
  ORDER BY score DESC
  RETURN a AS artist, score
UNION ALL
  MATCH (u)-[:SIMILAR_TO]->(twin:User)-[:FOLLOWS]->(a:Artist)
  WITH u, a, sum(twin.similarity) AS score
  ORDER BY score DESC
  RETURN a AS artist, score
}
WITH artist, sum(score) AS total_score, u
WHERE NOT (u)-[:FOLLOWS]->(artist)
RETURN artist.artistId AS Id, artist.name AS artist, apoc.number.format(total_score, '0.000') AS score
ORDER BY total_score DESC LIMIT 25;

// Music recommendations based on the user's liked albums
MATCH (rand_u: User) WITH rand_u ORDER BY rand() LIMIT 1
MATCH (u: User { userId: rand_u.userId })-[:LIKED]->(t:Track)<-[:HAS_TRACK]-(a:Album)
WITH u, count(DISTINCT t) as liked_tracks, a
WHERE liked_tracks > 0 AND liked_tracks <= 2
WITH u, a, liked_tracks
MATCH (a)-[:HAS_TRACK]->(t:Track)
WHERE NOT (u)-[:LIKED|LISTENED]->(t) AND NOT (duration.between(u.birthDate, date()).years < 18 AND t.isExplicit = true)
RETURN t.title, a.title, [(t)<-[:PERFORMED]-(ar:Artist) | ar.name ] AS artists, toString(duration({ seconds: t.durationSec }).minutes) + ':' + right('0' + toString(duration({ seconds: t.durationSec }).secondsOfMinute), 2) AS duration
ORDER BY liked_tracks DESC, a.releaseYear DESC, t.releaseYear DESC