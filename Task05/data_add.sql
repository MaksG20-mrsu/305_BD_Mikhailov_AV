-- Task05. Выполнить после db_init.sql в той же базе.
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;

INSERT INTO occupations (name) VALUES ('student')
ON CONFLICT(name) DO NOTHING;

-- Дату регистрации устанавливает DEFAULT по местному времени компьютера.
WITH classmates(first_name, last_name, email, gender) AS (
    VALUES
    ('Александр', 'Михайлов', 'alexander.mikhailov@example.com', 'male'),
    ('Виктория', 'Лаптева', 'victoria.lapteva@example.com', 'female'),
    ('Александр', 'Лушаев', 'alexander.lushaev@example.com', 'male'),
    ('Алексей', 'Мурашов', 'alexey.murashov@example.com', 'male'),
    ('Виталий', 'Осипов', 'vitaly.osipov@example.com', 'male')
)
INSERT INTO users (first_name, last_name, email, gender, occupation_id)
SELECT first_name, last_name, email, gender,
       (SELECT id FROM occupations WHERE name = 'student')
FROM classmates WHERE true
ON CONFLICT(email) DO NOTHING;

-- Временный список нужен только на время выполнения скрипта.
CREATE TEMP TABLE new_reviews (
    title TEXT NOT NULL,
    year INTEGER NOT NULL,
    genre TEXT NOT NULL,
    rating REAL NOT NULL,
    review TEXT NOT NULL,
    PRIMARY KEY (title, year)
);

INSERT INTO new_reviews (title, year, genre, rating, review) VALUES
    ('Дюна: Часть вторая', 2024, 'Sci-Fi', 5.0,
     'Больше всего запомнилась сцена первой поездки Пола на песчаном черве.'),
    ('Оппенгеймер', 2023, 'Drama', 4.5,
     'Понравилось, как меняется восприятие героя во время слушаний.'),
    ('Барби', 2023, 'Comedy', 4.0,
     'Особенно смешными получились музыкальные сцены с Кеном.');

INSERT INTO genres (name)
SELECT DISTINCT genre FROM new_reviews WHERE true
ON CONFLICT(name) DO NOTHING;

INSERT INTO movies (title, year)
SELECT n.title, n.year FROM new_reviews AS n
WHERE NOT EXISTS (
    SELECT 1 FROM movies AS m WHERE m.title = n.title AND m.year = n.year
);

-- Проверяем однозначность совпадения для каждого из трёх выбранных фильмов.
-- В остальных данных одноимённые фильмы одного года разрешены.
CREATE TEMP TABLE selected_movies (
    title TEXT NOT NULL,
    year INTEGER NOT NULL,
    movie_id INTEGER NOT NULL,
    PRIMARY KEY (title, year)
);
INSERT OR ROLLBACK INTO selected_movies
SELECT n.title, n.year, m.id
FROM new_reviews AS n
JOIN movies AS m ON m.title = n.title AND m.year = n.year;

INSERT INTO movie_genres (movie_id, genre_id)
SELECT m.movie_id, g.id
FROM selected_movies AS m
JOIN new_reviews AS n USING (title, year)
JOIN genres AS g ON g.name = n.genre
WHERE true
ON CONFLICT(movie_id, genre_id) DO NOTHING;

INSERT INTO ratings (user_id, movie_id, rating, review)
SELECT u.id, m.movie_id, n.rating, n.review
FROM new_reviews AS n
JOIN selected_movies AS m USING (title, year)
CROSS JOIN users AS u
WHERE u.email = 'alexander.mikhailov@example.com'
ON CONFLICT(user_id, movie_id) DO NOTHING;

DROP TABLE selected_movies;
DROP TABLE new_reviews;
COMMIT;
PRAGMA foreign_key_check;
