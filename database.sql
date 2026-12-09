-- ============================================================
--  CineSuggest database  (MySQL / MariaDB, works with XAMPP)
--  Import this file once in phpMyAdmin (Import tab) or run:
--     mysql -u root -p < database.sql
--  Running it again resets the database to a fresh state.
-- ============================================================
CREATE DATABASE IF NOT EXISTS cinesuggest CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE cinesuggest;
SET NAMES utf8mb4;

SET FOREIGN_KEY_CHECKS = 0;
DROP VIEW  IF EXISTS v_liked;
DROP VIEW  IF EXISTS v_movie_stats;
DROP TABLE IF EXISTS admin_log, watchlist, login_attempts, chat_messages, room_votes, room_members, room_movies, rooms,
                     ratings, likes, movie_occasions, movie_moods, movies, genres, users;
SET FOREIGN_KEY_CHECKS = 1;

-- 1. Users: login details. The password is stored hashed (PHP password_hash), never as plain text.
--    username is chosen by the user and is UNIQUE. The collation makes it case-insensitive (Movie_Fan = movie_fan).
CREATE TABLE users (
  id            INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  email         VARCHAR(120) NOT NULL UNIQUE,
  password_hash VARCHAR(255) NOT NULL,
  username      VARCHAR(20)  NULL UNIQUE,
  role          ENUM('user','admin') NOT NULL DEFAULT 'user',   -- admins can open admin.html
  is_blocked    TINYINT(1) NOT NULL DEFAULT 0,                  -- 1 = blocked by an admin, cannot log in
  totp_secret   VARCHAR(64) NULL,                               -- 2-step login key (admins only)
  totp_enabled  TINYINT(1) NOT NULL DEFAULT 0,                  -- 1 = admin finished the 2-step setup
  totp_last_step BIGINT UNSIGNED NULL,                          -- last code used (a code works only once)
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  last_login    DATETIME NULL
) ENGINE=InnoDB;

-- 2. Movies and their genre
CREATE TABLE genres (
  id   TINYINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(30) NOT NULL UNIQUE
) ENGINE=InnoDB;

CREATE TABLE movies (
  id           SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  title        VARCHAR(120) NOT NULL UNIQUE,
  release_year SMALLINT UNSIGNED NOT NULL,
  genre_id     TINYINT UNSIGNED NOT NULL,
  imdb_rating  DECIMAL(3,1) NOT NULL,
  rt_score     TINYINT UNSIGNED NULL,            -- Rotten Tomatoes critic score in percent
  emoji        VARCHAR(8) NOT NULL DEFAULT '🎬',
  hue          SMALLINT UNSIGNED NOT NULL DEFAULT 200,
  tmdb_id      INT UNSIGNED NULL UNIQUE,         -- id on themoviedb.org (set by tools/import-movies.php)
  runtime      SMALLINT UNSIGNED NULL,           -- minutes
  rating_source ENUM('imdb','tmdb') NOT NULL DEFAULT 'imdb',   -- where imdb_rating came from
  poster_url   VARCHAR(500) NULL,                -- optional: link or file path of the real poster
  trailer_url  VARCHAR(255) NULL,                -- optional: YouTube link of the official trailer
  CONSTRAINT fk_movie_genre FOREIGN KEY (genre_id) REFERENCES genres(id),
  CONSTRAINT ck_imdb CHECK (imdb_rating BETWEEN 0 AND 10)
) ENGINE=InnoDB;

-- A movie can have several moods and several occasions
CREATE TABLE movie_moods (
  movie_id SMALLINT UNSIGNED NOT NULL,
  mood     ENUM('feel-good','light','intense') NOT NULL,
  PRIMARY KEY (movie_id, mood),
  CONSTRAINT fk_mm_movie FOREIGN KEY (movie_id) REFERENCES movies(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE movie_occasions (
  movie_id SMALLINT UNSIGNED NOT NULL,
  occasion ENUM('family','late','short') NOT NULL,
  PRIMARY KEY (movie_id, occasion),
  CONSTRAINT fk_mo_movie FOREIGN KEY (movie_id) REFERENCES movies(id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- 3. Likes: a row is added when a user likes a movie and deleted when the user removes the like
CREATE TABLE likes (
  user_id  INT UNSIGNED NOT NULL,
  movie_id SMALLINT UNSIGNED NOT NULL,
  liked_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (user_id, movie_id),
  KEY idx_likes_movie (movie_id),
  CONSTRAINT fk_like_user  FOREIGN KEY (user_id)  REFERENCES users(id)  ON DELETE CASCADE,
  CONSTRAINT fk_like_movie FOREIGN KEY (movie_id) REFERENCES movies(id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- 4. Ratings by logged-in users (1 to 5 stars, one rating per user per movie)
CREATE TABLE ratings (
  user_id    INT UNSIGNED NOT NULL,
  movie_id   SMALLINT UNSIGNED NOT NULL,
  stars      TINYINT UNSIGNED NOT NULL,
  rated_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (user_id, movie_id),
  KEY idx_rating_movie (movie_id),
  CONSTRAINT fk_rate_user  FOREIGN KEY (user_id)  REFERENCES users(id)  ON DELETE CASCADE,
  CONSTRAINT fk_rate_movie FOREIGN KEY (movie_id) REFERENCES movies(id) ON DELETE CASCADE,
  CONSTRAINT ck_stars CHECK (stars BETWEEN 1 AND 5)
) ENGINE=InnoDB;

-- 4b. Watchlist: "watch later" and "already watched" (a different thing from liking a movie)
CREATE TABLE watchlist (
  user_id  INT UNSIGNED NOT NULL,
  movie_id SMALLINT UNSIGNED NOT NULL,
  status   ENUM('want','watched') NOT NULL,
  added_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (user_id, movie_id),
  KEY idx_watch_movie (movie_id),
  CONSTRAINT fk_watch_user  FOREIGN KEY (user_id)  REFERENCES users(id)  ON DELETE CASCADE,
  CONSTRAINT fk_watch_movie FOREIGN KEY (movie_id) REFERENCES movies(id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- 5. Group watch: private voting rooms, joined with a code
CREATE TABLE rooms (
  id         INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  code       CHAR(7) NOT NULL UNIQUE,            -- like ABCD-42
  name       VARCHAR(30) NOT NULL,
  owner_id   INT UNSIGNED NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_room_owner FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE room_movies (            -- the movies people can vote for in a room
  room_id  INT UNSIGNED NOT NULL,
  movie_id SMALLINT UNSIGNED NOT NULL,
  PRIMARY KEY (room_id, movie_id),
  CONSTRAINT fk_rm_room  FOREIGN KEY (room_id)  REFERENCES rooms(id)  ON DELETE CASCADE,
  CONSTRAINT fk_rm_movie FOREIGN KEY (movie_id) REFERENCES movies(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE room_members (
  room_id   INT UNSIGNED NOT NULL,
  user_id   INT UNSIGNED NOT NULL,
  joined_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (room_id, user_id),
  CONSTRAINT fk_mem_room FOREIGN KEY (room_id) REFERENCES rooms(id) ON DELETE CASCADE,
  CONSTRAINT fk_mem_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE room_votes (             -- one vote per user per room, and it can be changed
  room_id  INT UNSIGNED NOT NULL,
  user_id  INT UNSIGNED NOT NULL,
  movie_id SMALLINT UNSIGNED NOT NULL,
  voted_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (room_id, user_id),
  CONSTRAINT fk_vote_member FOREIGN KEY (room_id, user_id)  REFERENCES room_members(room_id, user_id) ON DELETE CASCADE,
  CONSTRAINT fk_vote_movie  FOREIGN KEY (room_id, movie_id) REFERENCES room_movies(room_id, movie_id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- 6. World chat: every logged-in user can post (times are stored in UTC)
CREATE TABLE chat_messages (
  id         BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  user_id    INT UNSIGNED NOT NULL,
  message    VARCHAR(200) NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY idx_chat_time (created_at),
  CONSTRAINT fk_chat_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- 7. Login attempts: used to slow down password guessing (5 wrong tries in 15 minutes)
CREATE TABLE login_attempts (
  id           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  email        VARCHAR(120) NOT NULL,
  ip           VARCHAR(45) NOT NULL,
  success      TINYINT(1) NOT NULL,
  attempted_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY idx_attempt (email, attempted_at)
) ENGINE=InnoDB;

-- 8. Admin log: everything an admin changes is written here (who, what, when)
CREATE TABLE admin_log (
  id         BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  admin_id   INT UNSIGNED NULL,
  action     VARCHAR(40) NOT NULL,
  details    VARCHAR(255) NOT NULL DEFAULT '',
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY idx_log_time (created_at),
  CONSTRAINT fk_log_admin FOREIGN KEY (admin_id) REFERENCES users(id) ON DELETE SET NULL
) ENGINE=InnoDB;

-- ---------- Views ----------
-- Everything a user "liked": a like, or a rating of 4 or 5 stars. "Users who also liked" is built on this view.
CREATE VIEW v_liked AS
  SELECT user_id, movie_id FROM likes
  UNION
  SELECT user_id, movie_id FROM ratings WHERE stars >= 4;

-- Likes and user-rating summary for each movie
CREATE VIEW v_movie_stats AS
  SELECT m.id AS movie_id, m.title,
         (SELECT COUNT(*) FROM likes l WHERE l.movie_id = m.id) AS like_count,
         (SELECT COUNT(*) FROM ratings r WHERE r.movie_id = m.id) AS rating_count,
         (SELECT ROUND(AVG(r.stars), 1) FROM ratings r WHERE r.movie_id = m.id) AS avg_stars
  FROM movies m;

-- ---------- Movie data ----------

INSERT INTO genres (name) VALUES
  ('Action'),
  ('Adventure'),
  ('Animation'),
  ('Comedy'),
  ('Crime'),
  ('Documentary'),
  ('Drama'),
  ('Family'),
  ('Fantasy'),
  ('Horror'),
  ('Mystery'),
  ('Romance'),
  ('Sci-Fi'),
  ('Thriller');

INSERT INTO movies (title, release_year, genre_id, imdb_rating, rt_score, emoji, hue) VALUES
  ('3 Idiots',2009,(SELECT id FROM genres WHERE name='Comedy'),8.4,100,'🎓',330),
  ('Zindagi Na Milegi Dobara',2011,(SELECT id FROM genres WHERE name='Adventure'),8.1,92,'🏖️',190),
  ('Andhadhun',2018,(SELECT id FROM genres WHERE name='Thriller'),8.2,93,'🎹',270),
  ('Coco',2017,(SELECT id FROM genres WHERE name='Animation'),8.4,97,'💀',20),
  ('Inception',2010,(SELECT id FROM genres WHERE name='Sci-Fi'),8.8,87,'🌀',250),
  ('Interstellar',2014,(SELECT id FROM genres WHERE name='Sci-Fi'),8.7,73,'🚀',225),
  ('Parasite',2019,(SELECT id FROM genres WHERE name='Thriller'),8.5,99,'🏠',350),
  ('Spider-Verse',2018,(SELECT id FROM genres WHERE name='Animation'),8.4,97,'🕷️',300),
  ('The Dark Knight',2008,(SELECT id FROM genres WHERE name='Action'),9.0,94,'🦇',265),
  ('Paddington 2',2017,(SELECT id FROM genres WHERE name='Family'),7.8,99,'🧸',35),
  ('Inside Out',2015,(SELECT id FROM genres WHERE name='Animation'),8.1,98,'🧠',45),
  ('Grand Budapest Hotel',2014,(SELECT id FROM genres WHERE name='Comedy'),8.1,92,'🏨',15),
  ('Dilwale Dulhania Le Jayenge',1995,(SELECT id FROM genres WHERE name='Romance'),8.0,87,'🚂',350),
  ('Tumbbad',2018,(SELECT id FROM genres WHERE name='Horror'),8.2,91,'🏺',30),
  ('Harry Potter and the Philosopher''s Stone',2001,(SELECT id FROM genres WHERE name='Fantasy'),7.6,81,'🪄',260),
  ('Knives Out',2019,(SELECT id FROM genres WHERE name='Mystery'),7.9,97,'🔪',140),
  ('Drishyam',2015,(SELECT id FROM genres WHERE name='Crime'),8.2,88,'🎞️',200),
  ('Dangal',2016,(SELECT id FROM genres WHERE name='Drama'),8.3,88,'🤼',20),
  ('Free Solo',2018,(SELECT id FROM genres WHERE name='Documentary'),8.1,98,'🧗',200);

INSERT INTO movie_moods (movie_id, mood) VALUES
  ((SELECT id FROM movies WHERE title='3 Idiots'),'light'),
  ((SELECT id FROM movies WHERE title='3 Idiots'),'feel-good'),
  ((SELECT id FROM movies WHERE title='Zindagi Na Milegi Dobara'),'feel-good'),
  ((SELECT id FROM movies WHERE title='Zindagi Na Milegi Dobara'),'light'),
  ((SELECT id FROM movies WHERE title='Andhadhun'),'intense'),
  ((SELECT id FROM movies WHERE title='Coco'),'feel-good'),
  ((SELECT id FROM movies WHERE title='Inception'),'intense'),
  ((SELECT id FROM movies WHERE title='Interstellar'),'intense'),
  ((SELECT id FROM movies WHERE title='Parasite'),'intense'),
  ((SELECT id FROM movies WHERE title='Spider-Verse'),'light'),
  ((SELECT id FROM movies WHERE title='Spider-Verse'),'feel-good'),
  ((SELECT id FROM movies WHERE title='The Dark Knight'),'intense'),
  ((SELECT id FROM movies WHERE title='Paddington 2'),'feel-good'),
  ((SELECT id FROM movies WHERE title='Paddington 2'),'light'),
  ((SELECT id FROM movies WHERE title='Inside Out'),'feel-good'),
  ((SELECT id FROM movies WHERE title='Inside Out'),'light'),
  ((SELECT id FROM movies WHERE title='Grand Budapest Hotel'),'light'),
  ((SELECT id FROM movies WHERE title='Dilwale Dulhania Le Jayenge'),'feel-good'),
  ((SELECT id FROM movies WHERE title='Dilwale Dulhania Le Jayenge'),'light'),
  ((SELECT id FROM movies WHERE title='Tumbbad'),'intense'),
  ((SELECT id FROM movies WHERE title='Harry Potter and the Philosopher''s Stone'),'feel-good'),
  ((SELECT id FROM movies WHERE title='Harry Potter and the Philosopher''s Stone'),'light'),
  ((SELECT id FROM movies WHERE title='Knives Out'),'light'),
  ((SELECT id FROM movies WHERE title='Drishyam'),'intense'),
  ((SELECT id FROM movies WHERE title='Dangal'),'feel-good'),
  ((SELECT id FROM movies WHERE title='Dangal'),'intense'),
  ((SELECT id FROM movies WHERE title='Free Solo'),'intense');

INSERT INTO movie_occasions (movie_id, occasion) VALUES
  ((SELECT id FROM movies WHERE title='3 Idiots'),'family'),
  ((SELECT id FROM movies WHERE title='Zindagi Na Milegi Dobara'),'family'),
  ((SELECT id FROM movies WHERE title='Andhadhun'),'late'),
  ((SELECT id FROM movies WHERE title='Coco'),'family'),
  ((SELECT id FROM movies WHERE title='Coco'),'short'),
  ((SELECT id FROM movies WHERE title='Inception'),'late'),
  ((SELECT id FROM movies WHERE title='Interstellar'),'late'),
  ((SELECT id FROM movies WHERE title='Parasite'),'late'),
  ((SELECT id FROM movies WHERE title='Spider-Verse'),'family'),
  ((SELECT id FROM movies WHERE title='Spider-Verse'),'short'),
  ((SELECT id FROM movies WHERE title='The Dark Knight'),'late'),
  ((SELECT id FROM movies WHERE title='Paddington 2'),'family'),
  ((SELECT id FROM movies WHERE title='Paddington 2'),'short'),
  ((SELECT id FROM movies WHERE title='Inside Out'),'family'),
  ((SELECT id FROM movies WHERE title='Inside Out'),'short'),
  ((SELECT id FROM movies WHERE title='Grand Budapest Hotel'),'short'),
  ((SELECT id FROM movies WHERE title='Dilwale Dulhania Le Jayenge'),'family'),
  ((SELECT id FROM movies WHERE title='Tumbbad'),'late'),
  ((SELECT id FROM movies WHERE title='Harry Potter and the Philosopher''s Stone'),'family'),
  ((SELECT id FROM movies WHERE title='Knives Out'),'late'),
  ((SELECT id FROM movies WHERE title='Drishyam'),'late'),
  ((SELECT id FROM movies WHERE title='Dangal'),'family'),
  ((SELECT id FROM movies WHERE title='Free Solo'),'short');

-- ---------- Sample users (so the recommendations have data on a fresh install) ----------
-- These accounts cannot log in (their password hash is not a real hash).
-- Delete them any time:  DELETE FROM users WHERE email LIKE '%@sample.cinesuggest';

INSERT INTO users (email, password_hash, username) VALUES
  ('diya_01@sample.cinesuggest','!','diya_01'),
  ('kabir_02@sample.cinesuggest','!','kabir_02'),
  ('meera_03@sample.cinesuggest','!','meera_03'),
  ('rohan_04@sample.cinesuggest','!','rohan_04'),
  ('isha_05@sample.cinesuggest','!','isha_05'),
  ('vihaan_06@sample.cinesuggest','!','vihaan_06'),
  ('anaya_07@sample.cinesuggest','!','anaya_07'),
  ('arjun_08@sample.cinesuggest','!','arjun_08'),
  ('kiara_09@sample.cinesuggest','!','kiara_09'),
  ('ishaan_10@sample.cinesuggest','!','ishaan_10'),
  ('tara_11@sample.cinesuggest','!','tara_11'),
  ('reyansh_12@sample.cinesuggest','!','reyansh_12'),
  ('myra_13@sample.cinesuggest','!','myra_13'),
  ('advait_14@sample.cinesuggest','!','advait_14'),
  ('sara_15@sample.cinesuggest','!','sara_15'),
  ('dev_16@sample.cinesuggest','!','dev_16'),
  ('navya_17@sample.cinesuggest','!','navya_17'),
  ('veer_18@sample.cinesuggest','!','veer_18'),
  ('zoya_19@sample.cinesuggest','!','zoya_19'),
  ('aarav_20@sample.cinesuggest','!','aarav_20'),
  ('diya_21@sample.cinesuggest','!','diya_21'),
  ('kabir_22@sample.cinesuggest','!','kabir_22'),
  ('meera_23@sample.cinesuggest','!','meera_23'),
  ('rohan_24@sample.cinesuggest','!','rohan_24'),
  ('isha_25@sample.cinesuggest','!','isha_25'),
  ('vihaan_26@sample.cinesuggest','!','vihaan_26'),
  ('anaya_27@sample.cinesuggest','!','anaya_27'),
  ('arjun_28@sample.cinesuggest','!','arjun_28'),
  ('kiara_29@sample.cinesuggest','!','kiara_29'),
  ('ishaan_30@sample.cinesuggest','!','ishaan_30'),
  ('tara_31@sample.cinesuggest','!','tara_31'),
  ('reyansh_32@sample.cinesuggest','!','reyansh_32'),
  ('myra_33@sample.cinesuggest','!','myra_33'),
  ('advait_34@sample.cinesuggest','!','advait_34'),
  ('sara_35@sample.cinesuggest','!','sara_35'),
  ('dev_36@sample.cinesuggest','!','dev_36'),
  ('navya_37@sample.cinesuggest','!','navya_37'),
  ('veer_38@sample.cinesuggest','!','veer_38'),
  ('zoya_39@sample.cinesuggest','!','zoya_39'),
  ('aarav_40@sample.cinesuggest','!','aarav_40'),
  ('diya_41@sample.cinesuggest','!','diya_41'),
  ('kabir_42@sample.cinesuggest','!','kabir_42'),
  ('meera_43@sample.cinesuggest','!','meera_43'),
  ('rohan_44@sample.cinesuggest','!','rohan_44'),
  ('isha_45@sample.cinesuggest','!','isha_45'),
  ('vihaan_46@sample.cinesuggest','!','vihaan_46'),
  ('anaya_47@sample.cinesuggest','!','anaya_47'),
  ('arjun_48@sample.cinesuggest','!','arjun_48'),
  ('kiara_49@sample.cinesuggest','!','kiara_49'),
  ('ishaan_50@sample.cinesuggest','!','ishaan_50'),
  ('tara_51@sample.cinesuggest','!','tara_51'),
  ('reyansh_52@sample.cinesuggest','!','reyansh_52'),
  ('myra_53@sample.cinesuggest','!','myra_53'),
  ('advait_54@sample.cinesuggest','!','advait_54'),
  ('sara_55@sample.cinesuggest','!','sara_55'),
  ('dev_56@sample.cinesuggest','!','dev_56'),
  ('navya_57@sample.cinesuggest','!','navya_57'),
  ('veer_58@sample.cinesuggest','!','veer_58'),
  ('zoya_59@sample.cinesuggest','!','zoya_59'),
  ('aarav_60@sample.cinesuggest','!','aarav_60'),
  ('diya_61@sample.cinesuggest','!','diya_61'),
  ('kabir_62@sample.cinesuggest','!','kabir_62'),
  ('meera_63@sample.cinesuggest','!','meera_63'),
  ('rohan_64@sample.cinesuggest','!','rohan_64'),
  ('isha_65@sample.cinesuggest','!','isha_65'),
  ('vihaan_66@sample.cinesuggest','!','vihaan_66'),
  ('anaya_67@sample.cinesuggest','!','anaya_67'),
  ('arjun_68@sample.cinesuggest','!','arjun_68'),
  ('kiara_69@sample.cinesuggest','!','kiara_69'),
  ('ishaan_70@sample.cinesuggest','!','ishaan_70');

INSERT INTO likes (user_id, movie_id)
SELECT u.id, m.id FROM (
  SELECT 'diya_01' AS uname, 'Zindagi Na Milegi Dobara' AS title
  UNION ALL SELECT 'diya_01' AS uname, 'Interstellar' AS title
  UNION ALL SELECT 'diya_01' AS uname, 'Paddington 2' AS title
  UNION ALL SELECT 'diya_01' AS uname, 'Dilwale Dulhania Le Jayenge' AS title
  UNION ALL SELECT 'kabir_02' AS uname, 'Inception' AS title
  UNION ALL SELECT 'kabir_02' AS uname, 'Interstellar' AS title
  UNION ALL SELECT 'kabir_02' AS uname, 'Spider-Verse' AS title
  UNION ALL SELECT 'kabir_02' AS uname, 'The Dark Knight' AS title
  UNION ALL SELECT 'kabir_02' AS uname, 'Drishyam' AS title
  UNION ALL SELECT 'meera_03' AS uname, 'Zindagi Na Milegi Dobara' AS title
  UNION ALL SELECT 'meera_03' AS uname, 'Andhadhun' AS title
  UNION ALL SELECT 'meera_03' AS uname, 'Spider-Verse' AS title
  UNION ALL SELECT 'meera_03' AS uname, 'Paddington 2' AS title
  UNION ALL SELECT 'meera_03' AS uname, 'Grand Budapest Hotel' AS title
  UNION ALL SELECT 'meera_03' AS uname, 'Dilwale Dulhania Le Jayenge' AS title
  UNION ALL SELECT 'rohan_04' AS uname, 'Zindagi Na Milegi Dobara' AS title
  UNION ALL SELECT 'rohan_04' AS uname, 'Coco' AS title
  UNION ALL SELECT 'rohan_04' AS uname, 'Inception' AS title
  UNION ALL SELECT 'rohan_04' AS uname, 'Spider-Verse' AS title
  UNION ALL SELECT 'rohan_04' AS uname, 'Paddington 2' AS title
  UNION ALL SELECT 'rohan_04' AS uname, 'Inside Out' AS title
  UNION ALL SELECT 'rohan_04' AS uname, 'Drishyam' AS title
  UNION ALL SELECT 'rohan_04' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'rohan_04' AS uname, 'Free Solo' AS title
  UNION ALL SELECT 'isha_05' AS uname, '3 Idiots' AS title
  UNION ALL SELECT 'isha_05' AS uname, 'Zindagi Na Milegi Dobara' AS title
  UNION ALL SELECT 'isha_05' AS uname, 'Knives Out' AS title
  UNION ALL SELECT 'isha_05' AS uname, 'Drishyam' AS title
  UNION ALL SELECT 'isha_05' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'vihaan_06' AS uname, '3 Idiots' AS title
  UNION ALL SELECT 'vihaan_06' AS uname, 'Zindagi Na Milegi Dobara' AS title
  UNION ALL SELECT 'vihaan_06' AS uname, 'Coco' AS title
  UNION ALL SELECT 'vihaan_06' AS uname, 'Inception' AS title
  UNION ALL SELECT 'vihaan_06' AS uname, 'Inside Out' AS title
  UNION ALL SELECT 'vihaan_06' AS uname, 'Grand Budapest Hotel' AS title
  UNION ALL SELECT 'vihaan_06' AS uname, 'Dilwale Dulhania Le Jayenge' AS title
  UNION ALL SELECT 'vihaan_06' AS uname, 'Harry Potter and the Philosopher''s Stone' AS title
  UNION ALL SELECT 'vihaan_06' AS uname, 'Drishyam' AS title
  UNION ALL SELECT 'vihaan_06' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'anaya_07' AS uname, 'Andhadhun' AS title
  UNION ALL SELECT 'anaya_07' AS uname, 'Inception' AS title
  UNION ALL SELECT 'anaya_07' AS uname, 'Interstellar' AS title
  UNION ALL SELECT 'anaya_07' AS uname, 'Parasite' AS title
  UNION ALL SELECT 'anaya_07' AS uname, 'Tumbbad' AS title
  UNION ALL SELECT 'anaya_07' AS uname, 'Drishyam' AS title
  UNION ALL SELECT 'anaya_07' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'anaya_07' AS uname, 'Free Solo' AS title
  UNION ALL SELECT 'arjun_08' AS uname, 'Paddington 2' AS title
  UNION ALL SELECT 'arjun_08' AS uname, 'Inside Out' AS title
  UNION ALL SELECT 'arjun_08' AS uname, 'Knives Out' AS title
  UNION ALL SELECT 'kiara_09' AS uname, 'Zindagi Na Milegi Dobara' AS title
  UNION ALL SELECT 'kiara_09' AS uname, 'Coco' AS title
  UNION ALL SELECT 'kiara_09' AS uname, 'Spider-Verse' AS title
  UNION ALL SELECT 'kiara_09' AS uname, 'Paddington 2' AS title
  UNION ALL SELECT 'kiara_09' AS uname, 'Inside Out' AS title
  UNION ALL SELECT 'kiara_09' AS uname, 'Knives Out' AS title
  UNION ALL SELECT 'kiara_09' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'ishaan_10' AS uname, '3 Idiots' AS title
  UNION ALL SELECT 'ishaan_10' AS uname, 'Coco' AS title
  UNION ALL SELECT 'ishaan_10' AS uname, 'Spider-Verse' AS title
  UNION ALL SELECT 'ishaan_10' AS uname, 'Dilwale Dulhania Le Jayenge' AS title
  UNION ALL SELECT 'ishaan_10' AS uname, 'Harry Potter and the Philosopher''s Stone' AS title
  UNION ALL SELECT 'tara_11' AS uname, 'Zindagi Na Milegi Dobara' AS title
  UNION ALL SELECT 'tara_11' AS uname, 'Andhadhun' AS title
  UNION ALL SELECT 'tara_11' AS uname, 'Inception' AS title
  UNION ALL SELECT 'tara_11' AS uname, 'Interstellar' AS title
  UNION ALL SELECT 'tara_11' AS uname, 'The Dark Knight' AS title
  UNION ALL SELECT 'tara_11' AS uname, 'Grand Budapest Hotel' AS title
  UNION ALL SELECT 'tara_11' AS uname, 'Drishyam' AS title
  UNION ALL SELECT 'tara_11' AS uname, 'Free Solo' AS title
  UNION ALL SELECT 'reyansh_12' AS uname, '3 Idiots' AS title
  UNION ALL SELECT 'reyansh_12' AS uname, 'Coco' AS title
  UNION ALL SELECT 'reyansh_12' AS uname, 'Spider-Verse' AS title
  UNION ALL SELECT 'reyansh_12' AS uname, 'Harry Potter and the Philosopher''s Stone' AS title
  UNION ALL SELECT 'reyansh_12' AS uname, 'Knives Out' AS title
  UNION ALL SELECT 'myra_13' AS uname, '3 Idiots' AS title
  UNION ALL SELECT 'myra_13' AS uname, 'Spider-Verse' AS title
  UNION ALL SELECT 'myra_13' AS uname, 'Grand Budapest Hotel' AS title
  UNION ALL SELECT 'myra_13' AS uname, 'Harry Potter and the Philosopher''s Stone' AS title
  UNION ALL SELECT 'myra_13' AS uname, 'Knives Out' AS title
  UNION ALL SELECT 'myra_13' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'advait_14' AS uname, 'Zindagi Na Milegi Dobara' AS title
  UNION ALL SELECT 'advait_14' AS uname, 'Spider-Verse' AS title
  UNION ALL SELECT 'advait_14' AS uname, 'The Dark Knight' AS title
  UNION ALL SELECT 'advait_14' AS uname, 'Paddington 2' AS title
  UNION ALL SELECT 'advait_14' AS uname, 'Inside Out' AS title
  UNION ALL SELECT 'advait_14' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'sara_15' AS uname, 'Andhadhun' AS title
  UNION ALL SELECT 'sara_15' AS uname, 'Inception' AS title
  UNION ALL SELECT 'sara_15' AS uname, 'Interstellar' AS title
  UNION ALL SELECT 'sara_15' AS uname, 'Parasite' AS title
  UNION ALL SELECT 'sara_15' AS uname, 'The Dark Knight' AS title
  UNION ALL SELECT 'sara_15' AS uname, 'Tumbbad' AS title
  UNION ALL SELECT 'sara_15' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'dev_16' AS uname, '3 Idiots' AS title
  UNION ALL SELECT 'dev_16' AS uname, 'Inception' AS title
  UNION ALL SELECT 'dev_16' AS uname, 'Interstellar' AS title
  UNION ALL SELECT 'dev_16' AS uname, 'Paddington 2' AS title
  UNION ALL SELECT 'dev_16' AS uname, 'Inside Out' AS title
  UNION ALL SELECT 'dev_16' AS uname, 'Grand Budapest Hotel' AS title
  UNION ALL SELECT 'dev_16' AS uname, 'Dilwale Dulhania Le Jayenge' AS title
  UNION ALL SELECT 'dev_16' AS uname, 'Harry Potter and the Philosopher''s Stone' AS title
  UNION ALL SELECT 'dev_16' AS uname, 'Knives Out' AS title
  UNION ALL SELECT 'dev_16' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'navya_17' AS uname, '3 Idiots' AS title
  UNION ALL SELECT 'navya_17' AS uname, 'Spider-Verse' AS title
  UNION ALL SELECT 'navya_17' AS uname, 'Knives Out' AS title
  UNION ALL SELECT 'navya_17' AS uname, 'Drishyam' AS title
  UNION ALL SELECT 'veer_18' AS uname, '3 Idiots' AS title
  UNION ALL SELECT 'veer_18' AS uname, 'Zindagi Na Milegi Dobara' AS title
  UNION ALL SELECT 'veer_18' AS uname, 'Inception' AS title
  UNION ALL SELECT 'veer_18' AS uname, 'Interstellar' AS title
  UNION ALL SELECT 'veer_18' AS uname, 'Spider-Verse' AS title
  UNION ALL SELECT 'veer_18' AS uname, 'The Dark Knight' AS title
  UNION ALL SELECT 'veer_18' AS uname, 'Grand Budapest Hotel' AS title
  UNION ALL SELECT 'veer_18' AS uname, 'Dilwale Dulhania Le Jayenge' AS title
  UNION ALL SELECT 'veer_18' AS uname, 'Harry Potter and the Philosopher''s Stone' AS title
  UNION ALL SELECT 'veer_18' AS uname, 'Knives Out' AS title
  UNION ALL SELECT 'zoya_19' AS uname, '3 Idiots' AS title
  UNION ALL SELECT 'zoya_19' AS uname, 'Grand Budapest Hotel' AS title
  UNION ALL SELECT 'zoya_19' AS uname, 'Dilwale Dulhania Le Jayenge' AS title
  UNION ALL SELECT 'zoya_19' AS uname, 'Harry Potter and the Philosopher''s Stone' AS title
  UNION ALL SELECT 'zoya_19' AS uname, 'Knives Out' AS title
  UNION ALL SELECT 'aarav_20' AS uname, '3 Idiots' AS title
  UNION ALL SELECT 'aarav_20' AS uname, 'Coco' AS title
  UNION ALL SELECT 'aarav_20' AS uname, 'Drishyam' AS title
  UNION ALL SELECT 'diya_21' AS uname, 'Zindagi Na Milegi Dobara' AS title
  UNION ALL SELECT 'diya_21' AS uname, 'Inception' AS title
  UNION ALL SELECT 'diya_21' AS uname, 'Interstellar' AS title
  UNION ALL SELECT 'diya_21' AS uname, 'Paddington 2' AS title
  UNION ALL SELECT 'diya_21' AS uname, 'Dilwale Dulhania Le Jayenge' AS title
  UNION ALL SELECT 'diya_21' AS uname, 'Knives Out' AS title
  UNION ALL SELECT 'kabir_22' AS uname, 'Andhadhun' AS title
  UNION ALL SELECT 'kabir_22' AS uname, 'Coco' AS title
  UNION ALL SELECT 'kabir_22' AS uname, 'Parasite' AS title
  UNION ALL SELECT 'kabir_22' AS uname, 'The Dark Knight' AS title
  UNION ALL SELECT 'kabir_22' AS uname, 'Grand Budapest Hotel' AS title
  UNION ALL SELECT 'kabir_22' AS uname, 'Tumbbad' AS title
  UNION ALL SELECT 'kabir_22' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'kabir_22' AS uname, 'Free Solo' AS title
  UNION ALL SELECT 'meera_23' AS uname, 'Andhadhun' AS title
  UNION ALL SELECT 'meera_23' AS uname, 'The Dark Knight' AS title
  UNION ALL SELECT 'meera_23' AS uname, 'Harry Potter and the Philosopher''s Stone' AS title
  UNION ALL SELECT 'meera_23' AS uname, 'Drishyam' AS title
  UNION ALL SELECT 'meera_23' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'rohan_24' AS uname, 'The Dark Knight' AS title
  UNION ALL SELECT 'rohan_24' AS uname, 'Paddington 2' AS title
  UNION ALL SELECT 'rohan_24' AS uname, 'Inside Out' AS title
  UNION ALL SELECT 'rohan_24' AS uname, 'Grand Budapest Hotel' AS title
  UNION ALL SELECT 'rohan_24' AS uname, 'Dilwale Dulhania Le Jayenge' AS title
  UNION ALL SELECT 'rohan_24' AS uname, 'Harry Potter and the Philosopher''s Stone' AS title
  UNION ALL SELECT 'rohan_24' AS uname, 'Knives Out' AS title
  UNION ALL SELECT 'rohan_24' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'isha_25' AS uname, 'Interstellar' AS title
  UNION ALL SELECT 'isha_25' AS uname, 'Harry Potter and the Philosopher''s Stone' AS title
  UNION ALL SELECT 'isha_25' AS uname, 'Drishyam' AS title
  UNION ALL SELECT 'isha_25' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'vihaan_26' AS uname, 'Parasite' AS title
  UNION ALL SELECT 'vihaan_26' AS uname, 'The Dark Knight' AS title
  UNION ALL SELECT 'vihaan_26' AS uname, 'Drishyam' AS title
  UNION ALL SELECT 'vihaan_26' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'vihaan_26' AS uname, 'Free Solo' AS title
  UNION ALL SELECT 'anaya_27' AS uname, '3 Idiots' AS title
  UNION ALL SELECT 'anaya_27' AS uname, 'Zindagi Na Milegi Dobara' AS title
  UNION ALL SELECT 'anaya_27' AS uname, 'Inception' AS title
  UNION ALL SELECT 'anaya_27' AS uname, 'Interstellar' AS title
  UNION ALL SELECT 'anaya_27' AS uname, 'Spider-Verse' AS title
  UNION ALL SELECT 'anaya_27' AS uname, 'Paddington 2' AS title
  UNION ALL SELECT 'anaya_27' AS uname, 'Inside Out' AS title
  UNION ALL SELECT 'anaya_27' AS uname, 'Harry Potter and the Philosopher''s Stone' AS title
  UNION ALL SELECT 'anaya_27' AS uname, 'Knives Out' AS title
  UNION ALL SELECT 'arjun_28' AS uname, 'Andhadhun' AS title
  UNION ALL SELECT 'arjun_28' AS uname, 'Inception' AS title
  UNION ALL SELECT 'arjun_28' AS uname, 'Parasite' AS title
  UNION ALL SELECT 'arjun_28' AS uname, 'The Dark Knight' AS title
  UNION ALL SELECT 'arjun_28' AS uname, 'Inside Out' AS title
  UNION ALL SELECT 'arjun_28' AS uname, 'Drishyam' AS title
  UNION ALL SELECT 'arjun_28' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'arjun_28' AS uname, 'Free Solo' AS title
  UNION ALL SELECT 'kiara_29' AS uname, 'Inception' AS title
  UNION ALL SELECT 'kiara_29' AS uname, 'Interstellar' AS title
  UNION ALL SELECT 'kiara_29' AS uname, 'The Dark Knight' AS title
  UNION ALL SELECT 'kiara_29' AS uname, 'Inside Out' AS title
  UNION ALL SELECT 'kiara_29' AS uname, 'Drishyam' AS title
  UNION ALL SELECT 'kiara_29' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'ishaan_30' AS uname, 'Spider-Verse' AS title
  UNION ALL SELECT 'ishaan_30' AS uname, 'Paddington 2' AS title
  UNION ALL SELECT 'ishaan_30' AS uname, 'Inside Out' AS title
  UNION ALL SELECT 'ishaan_30' AS uname, 'Dilwale Dulhania Le Jayenge' AS title
  UNION ALL SELECT 'ishaan_30' AS uname, 'Harry Potter and the Philosopher''s Stone' AS title
  UNION ALL SELECT 'tara_31' AS uname, 'Zindagi Na Milegi Dobara' AS title
  UNION ALL SELECT 'tara_31' AS uname, 'Interstellar' AS title
  UNION ALL SELECT 'tara_31' AS uname, 'Inside Out' AS title
  UNION ALL SELECT 'tara_31' AS uname, 'Tumbbad' AS title
  UNION ALL SELECT 'tara_31' AS uname, 'Drishyam' AS title
  UNION ALL SELECT 'tara_31' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'reyansh_32' AS uname, '3 Idiots' AS title
  UNION ALL SELECT 'reyansh_32' AS uname, 'Zindagi Na Milegi Dobara' AS title
  UNION ALL SELECT 'reyansh_32' AS uname, 'Inside Out' AS title
  UNION ALL SELECT 'reyansh_32' AS uname, 'Knives Out' AS title
  UNION ALL SELECT 'myra_33' AS uname, 'Paddington 2' AS title
  UNION ALL SELECT 'myra_33' AS uname, 'Inside Out' AS title
  UNION ALL SELECT 'myra_33' AS uname, 'Grand Budapest Hotel' AS title
  UNION ALL SELECT 'myra_33' AS uname, 'Dilwale Dulhania Le Jayenge' AS title
  UNION ALL SELECT 'myra_33' AS uname, 'Knives Out' AS title
  UNION ALL SELECT 'myra_33' AS uname, 'Drishyam' AS title
  UNION ALL SELECT 'advait_34' AS uname, 'Andhadhun' AS title
  UNION ALL SELECT 'advait_34' AS uname, 'Parasite' AS title
  UNION ALL SELECT 'advait_34' AS uname, 'Spider-Verse' AS title
  UNION ALL SELECT 'advait_34' AS uname, 'The Dark Knight' AS title
  UNION ALL SELECT 'advait_34' AS uname, 'Paddington 2' AS title
  UNION ALL SELECT 'advait_34' AS uname, 'Tumbbad' AS title
  UNION ALL SELECT 'advait_34' AS uname, 'Knives Out' AS title
  UNION ALL SELECT 'sara_35' AS uname, '3 Idiots' AS title
  UNION ALL SELECT 'sara_35' AS uname, 'Zindagi Na Milegi Dobara' AS title
  UNION ALL SELECT 'sara_35' AS uname, 'Coco' AS title
  UNION ALL SELECT 'sara_35' AS uname, 'Inception' AS title
  UNION ALL SELECT 'sara_35' AS uname, 'Parasite' AS title
  UNION ALL SELECT 'sara_35' AS uname, 'Spider-Verse' AS title
  UNION ALL SELECT 'sara_35' AS uname, 'Knives Out' AS title
  UNION ALL SELECT 'sara_35' AS uname, 'Drishyam' AS title
  UNION ALL SELECT 'sara_35' AS uname, 'Free Solo' AS title
  UNION ALL SELECT 'dev_36' AS uname, 'Zindagi Na Milegi Dobara' AS title
  UNION ALL SELECT 'dev_36' AS uname, 'Inception' AS title
  UNION ALL SELECT 'dev_36' AS uname, 'Parasite' AS title
  UNION ALL SELECT 'dev_36' AS uname, 'Spider-Verse' AS title
  UNION ALL SELECT 'dev_36' AS uname, 'Dilwale Dulhania Le Jayenge' AS title
  UNION ALL SELECT 'dev_36' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'navya_37' AS uname, '3 Idiots' AS title
  UNION ALL SELECT 'navya_37' AS uname, 'Zindagi Na Milegi Dobara' AS title
  UNION ALL SELECT 'navya_37' AS uname, 'Parasite' AS title
  UNION ALL SELECT 'navya_37' AS uname, 'Inside Out' AS title
  UNION ALL SELECT 'navya_37' AS uname, 'Tumbbad' AS title
  UNION ALL SELECT 'navya_37' AS uname, 'Harry Potter and the Philosopher''s Stone' AS title
  UNION ALL SELECT 'veer_38' AS uname, 'Zindagi Na Milegi Dobara' AS title
  UNION ALL SELECT 'veer_38' AS uname, 'Paddington 2' AS title
  UNION ALL SELECT 'veer_38' AS uname, 'Inside Out' AS title
  UNION ALL SELECT 'veer_38' AS uname, 'Knives Out' AS title
  UNION ALL SELECT 'veer_38' AS uname, 'Drishyam' AS title
  UNION ALL SELECT 'zoya_39' AS uname, 'Paddington 2' AS title
  UNION ALL SELECT 'zoya_39' AS uname, 'Inside Out' AS title
  UNION ALL SELECT 'zoya_39' AS uname, 'Dilwale Dulhania Le Jayenge' AS title
  UNION ALL SELECT 'zoya_39' AS uname, 'Harry Potter and the Philosopher''s Stone' AS title
  UNION ALL SELECT 'aarav_40' AS uname, '3 Idiots' AS title
  UNION ALL SELECT 'aarav_40' AS uname, 'Coco' AS title
  UNION ALL SELECT 'aarav_40' AS uname, 'Parasite' AS title
  UNION ALL SELECT 'aarav_40' AS uname, 'Inside Out' AS title
  UNION ALL SELECT 'aarav_40' AS uname, 'Harry Potter and the Philosopher''s Stone' AS title
  UNION ALL SELECT 'aarav_40' AS uname, 'Drishyam' AS title
  UNION ALL SELECT 'aarav_40' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'diya_41' AS uname, 'Andhadhun' AS title
  UNION ALL SELECT 'diya_41' AS uname, 'Inception' AS title
  UNION ALL SELECT 'diya_41' AS uname, 'Parasite' AS title
  UNION ALL SELECT 'diya_41' AS uname, 'The Dark Knight' AS title
  UNION ALL SELECT 'diya_41' AS uname, 'Tumbbad' AS title
  UNION ALL SELECT 'diya_41' AS uname, 'Drishyam' AS title
  UNION ALL SELECT 'diya_41' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'kabir_42' AS uname, '3 Idiots' AS title
  UNION ALL SELECT 'kabir_42' AS uname, 'Zindagi Na Milegi Dobara' AS title
  UNION ALL SELECT 'kabir_42' AS uname, 'Andhadhun' AS title
  UNION ALL SELECT 'kabir_42' AS uname, 'Coco' AS title
  UNION ALL SELECT 'kabir_42' AS uname, 'Spider-Verse' AS title
  UNION ALL SELECT 'kabir_42' AS uname, 'Paddington 2' AS title
  UNION ALL SELECT 'kabir_42' AS uname, 'Inside Out' AS title
  UNION ALL SELECT 'kabir_42' AS uname, 'Harry Potter and the Philosopher''s Stone' AS title
  UNION ALL SELECT 'meera_43' AS uname, 'Coco' AS title
  UNION ALL SELECT 'meera_43' AS uname, 'Inception' AS title
  UNION ALL SELECT 'meera_43' AS uname, 'The Dark Knight' AS title
  UNION ALL SELECT 'meera_43' AS uname, 'Grand Budapest Hotel' AS title
  UNION ALL SELECT 'meera_43' AS uname, 'Drishyam' AS title
  UNION ALL SELECT 'meera_43' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'meera_43' AS uname, 'Free Solo' AS title
  UNION ALL SELECT 'rohan_44' AS uname, '3 Idiots' AS title
  UNION ALL SELECT 'rohan_44' AS uname, 'Inside Out' AS title
  UNION ALL SELECT 'rohan_44' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'isha_45' AS uname, 'Zindagi Na Milegi Dobara' AS title
  UNION ALL SELECT 'isha_45' AS uname, 'Inception' AS title
  UNION ALL SELECT 'isha_45' AS uname, 'Interstellar' AS title
  UNION ALL SELECT 'isha_45' AS uname, 'Inside Out' AS title
  UNION ALL SELECT 'isha_45' AS uname, 'Dilwale Dulhania Le Jayenge' AS title
  UNION ALL SELECT 'isha_45' AS uname, 'Tumbbad' AS title
  UNION ALL SELECT 'isha_45' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'vihaan_46' AS uname, '3 Idiots' AS title
  UNION ALL SELECT 'vihaan_46' AS uname, 'Zindagi Na Milegi Dobara' AS title
  UNION ALL SELECT 'vihaan_46' AS uname, 'Andhadhun' AS title
  UNION ALL SELECT 'vihaan_46' AS uname, 'Coco' AS title
  UNION ALL SELECT 'vihaan_46' AS uname, 'Spider-Verse' AS title
  UNION ALL SELECT 'vihaan_46' AS uname, 'Dilwale Dulhania Le Jayenge' AS title
  UNION ALL SELECT 'vihaan_46' AS uname, 'Harry Potter and the Philosopher''s Stone' AS title
  UNION ALL SELECT 'vihaan_46' AS uname, 'Drishyam' AS title
  UNION ALL SELECT 'vihaan_46' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'anaya_47' AS uname, '3 Idiots' AS title
  UNION ALL SELECT 'anaya_47' AS uname, 'Zindagi Na Milegi Dobara' AS title
  UNION ALL SELECT 'anaya_47' AS uname, 'Inception' AS title
  UNION ALL SELECT 'anaya_47' AS uname, 'Inside Out' AS title
  UNION ALL SELECT 'anaya_47' AS uname, 'Grand Budapest Hotel' AS title
  UNION ALL SELECT 'anaya_47' AS uname, 'Dilwale Dulhania Le Jayenge' AS title
  UNION ALL SELECT 'anaya_47' AS uname, 'Harry Potter and the Philosopher''s Stone' AS title
  UNION ALL SELECT 'arjun_48' AS uname, 'Zindagi Na Milegi Dobara' AS title
  UNION ALL SELECT 'arjun_48' AS uname, 'The Dark Knight' AS title
  UNION ALL SELECT 'arjun_48' AS uname, 'Paddington 2' AS title
  UNION ALL SELECT 'arjun_48' AS uname, 'Dilwale Dulhania Le Jayenge' AS title
  UNION ALL SELECT 'arjun_48' AS uname, 'Tumbbad' AS title
  UNION ALL SELECT 'kiara_49' AS uname, '3 Idiots' AS title
  UNION ALL SELECT 'kiara_49' AS uname, 'Zindagi Na Milegi Dobara' AS title
  UNION ALL SELECT 'kiara_49' AS uname, 'Parasite' AS title
  UNION ALL SELECT 'kiara_49' AS uname, 'Spider-Verse' AS title
  UNION ALL SELECT 'kiara_49' AS uname, 'Tumbbad' AS title
  UNION ALL SELECT 'kiara_49' AS uname, 'Harry Potter and the Philosopher''s Stone' AS title
  UNION ALL SELECT 'kiara_49' AS uname, 'Knives Out' AS title
  UNION ALL SELECT 'ishaan_50' AS uname, 'Zindagi Na Milegi Dobara' AS title
  UNION ALL SELECT 'ishaan_50' AS uname, 'Interstellar' AS title
  UNION ALL SELECT 'ishaan_50' AS uname, 'Parasite' AS title
  UNION ALL SELECT 'ishaan_50' AS uname, 'Drishyam' AS title
  UNION ALL SELECT 'tara_51' AS uname, 'Zindagi Na Milegi Dobara' AS title
  UNION ALL SELECT 'tara_51' AS uname, 'Coco' AS title
  UNION ALL SELECT 'tara_51' AS uname, 'Spider-Verse' AS title
  UNION ALL SELECT 'tara_51' AS uname, 'Paddington 2' AS title
  UNION ALL SELECT 'tara_51' AS uname, 'Inside Out' AS title
  UNION ALL SELECT 'tara_51' AS uname, 'Grand Budapest Hotel' AS title
  UNION ALL SELECT 'tara_51' AS uname, 'Tumbbad' AS title
  UNION ALL SELECT 'tara_51' AS uname, 'Harry Potter and the Philosopher''s Stone' AS title
  UNION ALL SELECT 'tara_51' AS uname, 'Knives Out' AS title
  UNION ALL SELECT 'reyansh_52' AS uname, 'Zindagi Na Milegi Dobara' AS title
  UNION ALL SELECT 'reyansh_52' AS uname, 'Andhadhun' AS title
  UNION ALL SELECT 'reyansh_52' AS uname, 'The Dark Knight' AS title
  UNION ALL SELECT 'reyansh_52' AS uname, 'Inside Out' AS title
  UNION ALL SELECT 'reyansh_52' AS uname, 'Grand Budapest Hotel' AS title
  UNION ALL SELECT 'reyansh_52' AS uname, 'Tumbbad' AS title
  UNION ALL SELECT 'reyansh_52' AS uname, 'Harry Potter and the Philosopher''s Stone' AS title
  UNION ALL SELECT 'reyansh_52' AS uname, 'Knives Out' AS title
  UNION ALL SELECT 'myra_53' AS uname, '3 Idiots' AS title
  UNION ALL SELECT 'myra_53' AS uname, 'Parasite' AS title
  UNION ALL SELECT 'myra_53' AS uname, 'Paddington 2' AS title
  UNION ALL SELECT 'myra_53' AS uname, 'Harry Potter and the Philosopher''s Stone' AS title
  UNION ALL SELECT 'myra_53' AS uname, 'Knives Out' AS title
  UNION ALL SELECT 'myra_53' AS uname, 'Free Solo' AS title
  UNION ALL SELECT 'advait_54' AS uname, '3 Idiots' AS title
  UNION ALL SELECT 'advait_54' AS uname, 'Zindagi Na Milegi Dobara' AS title
  UNION ALL SELECT 'advait_54' AS uname, 'Parasite' AS title
  UNION ALL SELECT 'advait_54' AS uname, 'Paddington 2' AS title
  UNION ALL SELECT 'advait_54' AS uname, 'Grand Budapest Hotel' AS title
  UNION ALL SELECT 'advait_54' AS uname, 'Dilwale Dulhania Le Jayenge' AS title
  UNION ALL SELECT 'advait_54' AS uname, 'Knives Out' AS title
  UNION ALL SELECT 'advait_54' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'sara_55' AS uname, '3 Idiots' AS title
  UNION ALL SELECT 'sara_55' AS uname, 'Zindagi Na Milegi Dobara' AS title
  UNION ALL SELECT 'sara_55' AS uname, 'Andhadhun' AS title
  UNION ALL SELECT 'sara_55' AS uname, 'Spider-Verse' AS title
  UNION ALL SELECT 'sara_55' AS uname, 'Paddington 2' AS title
  UNION ALL SELECT 'sara_55' AS uname, 'Dilwale Dulhania Le Jayenge' AS title
  UNION ALL SELECT 'sara_55' AS uname, 'Harry Potter and the Philosopher''s Stone' AS title
  UNION ALL SELECT 'sara_55' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'dev_56' AS uname, 'Zindagi Na Milegi Dobara' AS title
  UNION ALL SELECT 'dev_56' AS uname, 'Spider-Verse' AS title
  UNION ALL SELECT 'dev_56' AS uname, 'Dilwale Dulhania Le Jayenge' AS title
  UNION ALL SELECT 'dev_56' AS uname, 'Drishyam' AS title
  UNION ALL SELECT 'dev_56' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'navya_57' AS uname, 'Inception' AS title
  UNION ALL SELECT 'navya_57' AS uname, 'Parasite' AS title
  UNION ALL SELECT 'navya_57' AS uname, 'The Dark Knight' AS title
  UNION ALL SELECT 'navya_57' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'veer_58' AS uname, 'Zindagi Na Milegi Dobara' AS title
  UNION ALL SELECT 'veer_58' AS uname, 'The Dark Knight' AS title
  UNION ALL SELECT 'veer_58' AS uname, 'Inside Out' AS title
  UNION ALL SELECT 'veer_58' AS uname, 'Grand Budapest Hotel' AS title
  UNION ALL SELECT 'veer_58' AS uname, 'Dilwale Dulhania Le Jayenge' AS title
  UNION ALL SELECT 'veer_58' AS uname, 'Free Solo' AS title
  UNION ALL SELECT 'zoya_59' AS uname, '3 Idiots' AS title
  UNION ALL SELECT 'zoya_59' AS uname, 'Coco' AS title
  UNION ALL SELECT 'zoya_59' AS uname, 'Spider-Verse' AS title
  UNION ALL SELECT 'zoya_59' AS uname, 'Paddington 2' AS title
  UNION ALL SELECT 'zoya_59' AS uname, 'Inside Out' AS title
  UNION ALL SELECT 'zoya_59' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'aarav_60' AS uname, '3 Idiots' AS title
  UNION ALL SELECT 'aarav_60' AS uname, 'Andhadhun' AS title
  UNION ALL SELECT 'aarav_60' AS uname, 'Interstellar' AS title
  UNION ALL SELECT 'aarav_60' AS uname, 'Spider-Verse' AS title
  UNION ALL SELECT 'aarav_60' AS uname, 'The Dark Knight' AS title
  UNION ALL SELECT 'aarav_60' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'diya_61' AS uname, 'Andhadhun' AS title
  UNION ALL SELECT 'diya_61' AS uname, 'Inception' AS title
  UNION ALL SELECT 'diya_61' AS uname, 'Interstellar' AS title
  UNION ALL SELECT 'diya_61' AS uname, 'Parasite' AS title
  UNION ALL SELECT 'diya_61' AS uname, 'The Dark Knight' AS title
  UNION ALL SELECT 'diya_61' AS uname, 'Paddington 2' AS title
  UNION ALL SELECT 'diya_61' AS uname, 'Knives Out' AS title
  UNION ALL SELECT 'diya_61' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'diya_61' AS uname, 'Free Solo' AS title
  UNION ALL SELECT 'kabir_62' AS uname, 'Zindagi Na Milegi Dobara' AS title
  UNION ALL SELECT 'kabir_62' AS uname, 'Coco' AS title
  UNION ALL SELECT 'kabir_62' AS uname, 'Parasite' AS title
  UNION ALL SELECT 'kabir_62' AS uname, 'Paddington 2' AS title
  UNION ALL SELECT 'kabir_62' AS uname, 'Inside Out' AS title
  UNION ALL SELECT 'kabir_62' AS uname, 'Harry Potter and the Philosopher''s Stone' AS title
  UNION ALL SELECT 'kabir_62' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'meera_63' AS uname, 'Inception' AS title
  UNION ALL SELECT 'meera_63' AS uname, 'Interstellar' AS title
  UNION ALL SELECT 'meera_63' AS uname, 'Parasite' AS title
  UNION ALL SELECT 'meera_63' AS uname, 'The Dark Knight' AS title
  UNION ALL SELECT 'meera_63' AS uname, 'Tumbbad' AS title
  UNION ALL SELECT 'meera_63' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'rohan_64' AS uname, '3 Idiots' AS title
  UNION ALL SELECT 'rohan_64' AS uname, 'Zindagi Na Milegi Dobara' AS title
  UNION ALL SELECT 'rohan_64' AS uname, 'Inception' AS title
  UNION ALL SELECT 'rohan_64' AS uname, 'The Dark Knight' AS title
  UNION ALL SELECT 'rohan_64' AS uname, 'Harry Potter and the Philosopher''s Stone' AS title
  UNION ALL SELECT 'isha_65' AS uname, 'Zindagi Na Milegi Dobara' AS title
  UNION ALL SELECT 'isha_65' AS uname, 'Coco' AS title
  UNION ALL SELECT 'isha_65' AS uname, 'Spider-Verse' AS title
  UNION ALL SELECT 'isha_65' AS uname, 'Inside Out' AS title
  UNION ALL SELECT 'isha_65' AS uname, 'Grand Budapest Hotel' AS title
  UNION ALL SELECT 'isha_65' AS uname, 'Dilwale Dulhania Le Jayenge' AS title
  UNION ALL SELECT 'isha_65' AS uname, 'Harry Potter and the Philosopher''s Stone' AS title
  UNION ALL SELECT 'isha_65' AS uname, 'Drishyam' AS title
  UNION ALL SELECT 'vihaan_66' AS uname, '3 Idiots' AS title
  UNION ALL SELECT 'vihaan_66' AS uname, 'Zindagi Na Milegi Dobara' AS title
  UNION ALL SELECT 'vihaan_66' AS uname, 'Paddington 2' AS title
  UNION ALL SELECT 'vihaan_66' AS uname, 'Inside Out' AS title
  UNION ALL SELECT 'vihaan_66' AS uname, 'Grand Budapest Hotel' AS title
  UNION ALL SELECT 'vihaan_66' AS uname, 'Harry Potter and the Philosopher''s Stone' AS title
  UNION ALL SELECT 'anaya_67' AS uname, '3 Idiots' AS title
  UNION ALL SELECT 'anaya_67' AS uname, 'Coco' AS title
  UNION ALL SELECT 'anaya_67' AS uname, 'Spider-Verse' AS title
  UNION ALL SELECT 'anaya_67' AS uname, 'Inside Out' AS title
  UNION ALL SELECT 'arjun_68' AS uname, 'Inception' AS title
  UNION ALL SELECT 'arjun_68' AS uname, 'Inside Out' AS title
  UNION ALL SELECT 'arjun_68' AS uname, 'Grand Budapest Hotel' AS title
  UNION ALL SELECT 'arjun_68' AS uname, 'Tumbbad' AS title
  UNION ALL SELECT 'arjun_68' AS uname, 'Harry Potter and the Philosopher''s Stone' AS title
  UNION ALL SELECT 'arjun_68' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'kiara_69' AS uname, 'Andhadhun' AS title
  UNION ALL SELECT 'kiara_69' AS uname, 'Coco' AS title
  UNION ALL SELECT 'kiara_69' AS uname, 'Inception' AS title
  UNION ALL SELECT 'kiara_69' AS uname, 'Parasite' AS title
  UNION ALL SELECT 'kiara_69' AS uname, 'Tumbbad' AS title
  UNION ALL SELECT 'kiara_69' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'kiara_69' AS uname, 'Free Solo' AS title
  UNION ALL SELECT 'ishaan_70' AS uname, 'Interstellar' AS title
  UNION ALL SELECT 'ishaan_70' AS uname, 'Parasite' AS title
  UNION ALL SELECT 'ishaan_70' AS uname, 'Harry Potter and the Philosopher''s Stone' AS title
  UNION ALL SELECT 'ishaan_70' AS uname, 'Dangal' AS title
  UNION ALL SELECT 'ishaan_70' AS uname, 'Free Solo' AS title
) v JOIN users u ON u.username = v.uname JOIN movies m ON m.title = v.title;

INSERT INTO ratings (user_id, movie_id, stars)
SELECT u.id, m.id, v.stars FROM (
  SELECT 'diya_01' AS uname, 'Zindagi Na Milegi Dobara' AS title, 5 AS stars
  UNION ALL SELECT 'diya_01' AS uname, 'Interstellar' AS title, 5 AS stars
  UNION ALL SELECT 'kabir_02' AS uname, 'Inception' AS title, 5 AS stars
  UNION ALL SELECT 'kabir_02' AS uname, 'Interstellar' AS title, 5 AS stars
  UNION ALL SELECT 'meera_03' AS uname, 'Zindagi Na Milegi Dobara' AS title, 4 AS stars
  UNION ALL SELECT 'meera_03' AS uname, 'Andhadhun' AS title, 5 AS stars
  UNION ALL SELECT 'rohan_04' AS uname, 'Zindagi Na Milegi Dobara' AS title, 5 AS stars
  UNION ALL SELECT 'rohan_04' AS uname, 'Coco' AS title, 5 AS stars
  UNION ALL SELECT 'isha_05' AS uname, '3 Idiots' AS title, 5 AS stars
  UNION ALL SELECT 'isha_05' AS uname, 'Zindagi Na Milegi Dobara' AS title, 5 AS stars
  UNION ALL SELECT 'vihaan_06' AS uname, '3 Idiots' AS title, 5 AS stars
  UNION ALL SELECT 'vihaan_06' AS uname, 'Zindagi Na Milegi Dobara' AS title, 5 AS stars
  UNION ALL SELECT 'anaya_07' AS uname, 'Andhadhun' AS title, 4 AS stars
  UNION ALL SELECT 'anaya_07' AS uname, 'Inception' AS title, 4 AS stars
  UNION ALL SELECT 'arjun_08' AS uname, 'Paddington 2' AS title, 4 AS stars
  UNION ALL SELECT 'arjun_08' AS uname, 'Inside Out' AS title, 4 AS stars
  UNION ALL SELECT 'kiara_09' AS uname, 'Zindagi Na Milegi Dobara' AS title, 5 AS stars
  UNION ALL SELECT 'kiara_09' AS uname, 'Coco' AS title, 4 AS stars
  UNION ALL SELECT 'ishaan_10' AS uname, '3 Idiots' AS title, 5 AS stars
  UNION ALL SELECT 'ishaan_10' AS uname, 'Coco' AS title, 5 AS stars
  UNION ALL SELECT 'tara_11' AS uname, 'Zindagi Na Milegi Dobara' AS title, 5 AS stars
  UNION ALL SELECT 'tara_11' AS uname, 'Andhadhun' AS title, 5 AS stars
  UNION ALL SELECT 'reyansh_12' AS uname, '3 Idiots' AS title, 4 AS stars
  UNION ALL SELECT 'reyansh_12' AS uname, 'Coco' AS title, 4 AS stars
  UNION ALL SELECT 'myra_13' AS uname, '3 Idiots' AS title, 5 AS stars
  UNION ALL SELECT 'myra_13' AS uname, 'Spider-Verse' AS title, 5 AS stars
  UNION ALL SELECT 'advait_14' AS uname, 'Zindagi Na Milegi Dobara' AS title, 5 AS stars
  UNION ALL SELECT 'advait_14' AS uname, 'Spider-Verse' AS title, 4 AS stars
  UNION ALL SELECT 'sara_15' AS uname, 'Andhadhun' AS title, 4 AS stars
  UNION ALL SELECT 'sara_15' AS uname, 'Inception' AS title, 5 AS stars
  UNION ALL SELECT 'dev_16' AS uname, '3 Idiots' AS title, 5 AS stars
  UNION ALL SELECT 'dev_16' AS uname, 'Inception' AS title, 5 AS stars
  UNION ALL SELECT 'navya_17' AS uname, '3 Idiots' AS title, 5 AS stars
  UNION ALL SELECT 'navya_17' AS uname, 'Spider-Verse' AS title, 5 AS stars
  UNION ALL SELECT 'veer_18' AS uname, '3 Idiots' AS title, 5 AS stars
  UNION ALL SELECT 'veer_18' AS uname, 'Zindagi Na Milegi Dobara' AS title, 5 AS stars
  UNION ALL SELECT 'zoya_19' AS uname, '3 Idiots' AS title, 5 AS stars
  UNION ALL SELECT 'zoya_19' AS uname, 'Grand Budapest Hotel' AS title, 4 AS stars
  UNION ALL SELECT 'aarav_20' AS uname, '3 Idiots' AS title, 5 AS stars
  UNION ALL SELECT 'aarav_20' AS uname, 'Coco' AS title, 5 AS stars
  UNION ALL SELECT 'diya_21' AS uname, 'Zindagi Na Milegi Dobara' AS title, 4 AS stars
  UNION ALL SELECT 'diya_21' AS uname, 'Inception' AS title, 5 AS stars
  UNION ALL SELECT 'kabir_22' AS uname, 'Andhadhun' AS title, 4 AS stars
  UNION ALL SELECT 'kabir_22' AS uname, 'Coco' AS title, 4 AS stars
  UNION ALL SELECT 'meera_23' AS uname, 'Andhadhun' AS title, 5 AS stars
  UNION ALL SELECT 'meera_23' AS uname, 'The Dark Knight' AS title, 4 AS stars
  UNION ALL SELECT 'rohan_24' AS uname, 'The Dark Knight' AS title, 5 AS stars
  UNION ALL SELECT 'rohan_24' AS uname, 'Paddington 2' AS title, 4 AS stars
  UNION ALL SELECT 'isha_25' AS uname, 'Interstellar' AS title, 4 AS stars
  UNION ALL SELECT 'isha_25' AS uname, 'Harry Potter and the Philosopher''s Stone' AS title, 5 AS stars
  UNION ALL SELECT 'vihaan_26' AS uname, 'Parasite' AS title, 4 AS stars
  UNION ALL SELECT 'vihaan_26' AS uname, 'The Dark Knight' AS title, 4 AS stars
  UNION ALL SELECT 'anaya_27' AS uname, '3 Idiots' AS title, 5 AS stars
  UNION ALL SELECT 'anaya_27' AS uname, 'Zindagi Na Milegi Dobara' AS title, 5 AS stars
  UNION ALL SELECT 'arjun_28' AS uname, 'Andhadhun' AS title, 5 AS stars
  UNION ALL SELECT 'arjun_28' AS uname, 'Inception' AS title, 4 AS stars
  UNION ALL SELECT 'kiara_29' AS uname, 'Inception' AS title, 4 AS stars
  UNION ALL SELECT 'kiara_29' AS uname, 'Interstellar' AS title, 4 AS stars
  UNION ALL SELECT 'ishaan_30' AS uname, 'Spider-Verse' AS title, 5 AS stars
  UNION ALL SELECT 'ishaan_30' AS uname, 'Paddington 2' AS title, 5 AS stars
  UNION ALL SELECT 'tara_31' AS uname, 'Zindagi Na Milegi Dobara' AS title, 5 AS stars
  UNION ALL SELECT 'tara_31' AS uname, 'Interstellar' AS title, 5 AS stars
  UNION ALL SELECT 'reyansh_32' AS uname, '3 Idiots' AS title, 4 AS stars
  UNION ALL SELECT 'reyansh_32' AS uname, 'Zindagi Na Milegi Dobara' AS title, 4 AS stars
  UNION ALL SELECT 'myra_33' AS uname, 'Paddington 2' AS title, 4 AS stars
  UNION ALL SELECT 'myra_33' AS uname, 'Inside Out' AS title, 4 AS stars
  UNION ALL SELECT 'advait_34' AS uname, 'Andhadhun' AS title, 4 AS stars
  UNION ALL SELECT 'advait_34' AS uname, 'Parasite' AS title, 5 AS stars
  UNION ALL SELECT 'sara_35' AS uname, '3 Idiots' AS title, 5 AS stars
  UNION ALL SELECT 'sara_35' AS uname, 'Zindagi Na Milegi Dobara' AS title, 5 AS stars
  UNION ALL SELECT 'dev_36' AS uname, 'Zindagi Na Milegi Dobara' AS title, 5 AS stars
  UNION ALL SELECT 'dev_36' AS uname, 'Inception' AS title, 4 AS stars
  UNION ALL SELECT 'navya_37' AS uname, '3 Idiots' AS title, 4 AS stars
  UNION ALL SELECT 'navya_37' AS uname, 'Zindagi Na Milegi Dobara' AS title, 5 AS stars
  UNION ALL SELECT 'veer_38' AS uname, 'Zindagi Na Milegi Dobara' AS title, 5 AS stars
  UNION ALL SELECT 'veer_38' AS uname, 'Paddington 2' AS title, 5 AS stars
  UNION ALL SELECT 'zoya_39' AS uname, 'Paddington 2' AS title, 4 AS stars
  UNION ALL SELECT 'zoya_39' AS uname, 'Inside Out' AS title, 4 AS stars
  UNION ALL SELECT 'aarav_40' AS uname, '3 Idiots' AS title, 4 AS stars
  UNION ALL SELECT 'aarav_40' AS uname, 'Coco' AS title, 5 AS stars
  UNION ALL SELECT 'diya_41' AS uname, 'Andhadhun' AS title, 5 AS stars
  UNION ALL SELECT 'diya_41' AS uname, 'Inception' AS title, 5 AS stars
  UNION ALL SELECT 'kabir_42' AS uname, '3 Idiots' AS title, 5 AS stars
  UNION ALL SELECT 'kabir_42' AS uname, 'Zindagi Na Milegi Dobara' AS title, 5 AS stars
  UNION ALL SELECT 'meera_43' AS uname, 'Coco' AS title, 5 AS stars
  UNION ALL SELECT 'meera_43' AS uname, 'Inception' AS title, 4 AS stars
  UNION ALL SELECT 'rohan_44' AS uname, '3 Idiots' AS title, 5 AS stars
  UNION ALL SELECT 'rohan_44' AS uname, 'Inside Out' AS title, 5 AS stars
  UNION ALL SELECT 'isha_45' AS uname, 'Zindagi Na Milegi Dobara' AS title, 4 AS stars
  UNION ALL SELECT 'isha_45' AS uname, 'Inception' AS title, 5 AS stars
  UNION ALL SELECT 'vihaan_46' AS uname, '3 Idiots' AS title, 5 AS stars
  UNION ALL SELECT 'vihaan_46' AS uname, 'Zindagi Na Milegi Dobara' AS title, 5 AS stars
  UNION ALL SELECT 'anaya_47' AS uname, '3 Idiots' AS title, 5 AS stars
  UNION ALL SELECT 'anaya_47' AS uname, 'Zindagi Na Milegi Dobara' AS title, 4 AS stars
  UNION ALL SELECT 'arjun_48' AS uname, 'Zindagi Na Milegi Dobara' AS title, 4 AS stars
  UNION ALL SELECT 'arjun_48' AS uname, 'The Dark Knight' AS title, 4 AS stars
  UNION ALL SELECT 'kiara_49' AS uname, '3 Idiots' AS title, 4 AS stars
  UNION ALL SELECT 'kiara_49' AS uname, 'Zindagi Na Milegi Dobara' AS title, 5 AS stars
  UNION ALL SELECT 'ishaan_50' AS uname, 'Zindagi Na Milegi Dobara' AS title, 5 AS stars
  UNION ALL SELECT 'ishaan_50' AS uname, 'Interstellar' AS title, 5 AS stars
  UNION ALL SELECT 'tara_51' AS uname, 'Zindagi Na Milegi Dobara' AS title, 4 AS stars
  UNION ALL SELECT 'tara_51' AS uname, 'Coco' AS title, 5 AS stars
  UNION ALL SELECT 'reyansh_52' AS uname, 'Zindagi Na Milegi Dobara' AS title, 5 AS stars
  UNION ALL SELECT 'reyansh_52' AS uname, 'Andhadhun' AS title, 5 AS stars
  UNION ALL SELECT 'myra_53' AS uname, '3 Idiots' AS title, 4 AS stars
  UNION ALL SELECT 'myra_53' AS uname, 'Parasite' AS title, 4 AS stars
  UNION ALL SELECT 'advait_54' AS uname, '3 Idiots' AS title, 4 AS stars
  UNION ALL SELECT 'advait_54' AS uname, 'Zindagi Na Milegi Dobara' AS title, 5 AS stars
  UNION ALL SELECT 'sara_55' AS uname, '3 Idiots' AS title, 5 AS stars
  UNION ALL SELECT 'sara_55' AS uname, 'Zindagi Na Milegi Dobara' AS title, 4 AS stars
  UNION ALL SELECT 'dev_56' AS uname, 'Zindagi Na Milegi Dobara' AS title, 5 AS stars
  UNION ALL SELECT 'dev_56' AS uname, 'Spider-Verse' AS title, 4 AS stars
  UNION ALL SELECT 'navya_57' AS uname, 'Inception' AS title, 5 AS stars
  UNION ALL SELECT 'navya_57' AS uname, 'Parasite' AS title, 5 AS stars
  UNION ALL SELECT 'veer_58' AS uname, 'Zindagi Na Milegi Dobara' AS title, 5 AS stars
  UNION ALL SELECT 'veer_58' AS uname, 'The Dark Knight' AS title, 4 AS stars
  UNION ALL SELECT 'zoya_59' AS uname, '3 Idiots' AS title, 4 AS stars
  UNION ALL SELECT 'zoya_59' AS uname, 'Coco' AS title, 5 AS stars
  UNION ALL SELECT 'aarav_60' AS uname, '3 Idiots' AS title, 5 AS stars
  UNION ALL SELECT 'aarav_60' AS uname, 'Andhadhun' AS title, 4 AS stars
  UNION ALL SELECT 'diya_61' AS uname, 'Andhadhun' AS title, 5 AS stars
  UNION ALL SELECT 'diya_61' AS uname, 'Inception' AS title, 5 AS stars
  UNION ALL SELECT 'kabir_62' AS uname, 'Zindagi Na Milegi Dobara' AS title, 5 AS stars
  UNION ALL SELECT 'kabir_62' AS uname, 'Coco' AS title, 4 AS stars
  UNION ALL SELECT 'meera_63' AS uname, 'Inception' AS title, 5 AS stars
  UNION ALL SELECT 'meera_63' AS uname, 'Interstellar' AS title, 5 AS stars
  UNION ALL SELECT 'rohan_64' AS uname, '3 Idiots' AS title, 5 AS stars
  UNION ALL SELECT 'rohan_64' AS uname, 'Zindagi Na Milegi Dobara' AS title, 4 AS stars
  UNION ALL SELECT 'isha_65' AS uname, 'Zindagi Na Milegi Dobara' AS title, 5 AS stars
  UNION ALL SELECT 'isha_65' AS uname, 'Coco' AS title, 4 AS stars
  UNION ALL SELECT 'vihaan_66' AS uname, '3 Idiots' AS title, 5 AS stars
  UNION ALL SELECT 'vihaan_66' AS uname, 'Zindagi Na Milegi Dobara' AS title, 5 AS stars
  UNION ALL SELECT 'anaya_67' AS uname, '3 Idiots' AS title, 5 AS stars
  UNION ALL SELECT 'anaya_67' AS uname, 'Coco' AS title, 4 AS stars
  UNION ALL SELECT 'arjun_68' AS uname, 'Inception' AS title, 4 AS stars
  UNION ALL SELECT 'arjun_68' AS uname, 'Inside Out' AS title, 4 AS stars
  UNION ALL SELECT 'kiara_69' AS uname, 'Andhadhun' AS title, 4 AS stars
  UNION ALL SELECT 'kiara_69' AS uname, 'Coco' AS title, 5 AS stars
  UNION ALL SELECT 'ishaan_70' AS uname, 'Interstellar' AS title, 5 AS stars
  UNION ALL SELECT 'ishaan_70' AS uname, 'Parasite' AS title, 4 AS stars
) v JOIN users u ON u.username = v.uname JOIN movies m ON m.title = v.title;

INSERT INTO chat_messages (user_id, message, created_at)
SELECT id, 'Welcome to the World chat! Which movie are you watching tonight?', UTC_TIMESTAMP() FROM users WHERE username='diya_01';

INSERT INTO chat_messages (user_id, message, created_at)
SELECT id, 'Andhadhun is a must watch, no spoilers please.', UTC_TIMESTAMP() FROM users WHERE username='kabir_02';
