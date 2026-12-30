// SPDX-License-Identifier: GPL-3.0-or-later
// The film a song is written to. FILM=tour (default) or FILM=short. Its moments come straight from the table of the film,
// so a song always knows where the picture is now.
import films from '../../film/tour-film/timeline.cjs';
export const FILM = process.env.FILM || 'tour';
const film = films[FILM], cues = films.cues(film), acts = films.acts(film);
export const TOTAL = film.frames / film.fps, BPM = film.bpm, ACTS = acts;
export const CUES = cues.map(c => [c.name, c.t, c.role]);
export const ALL = Object.fromEntries([...cues, ...acts].map(c => [c.name, c.all ?? [c.t]]));
export const T = Object.fromEntries(Object.entries(ALL).map(([name, all]) => [name, all[0]]));
export const has = name => name in T;
