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
