//! Title and comment of the activities and the effect scores the user corrected, as Mac and iPhone
//! exchange them (`docs/adr/0018-title-and-description.md`, `0022-effect-score-correction.md`). Each has the time of its last change by the user, which
//! [`activities::update`] notes. A title the Mac made up on import is none of the user, so the
//! iPhone never hears of it.

use rusqlite::{Connection, Row, params};
use serde::{Deserialize, Serialize};

use super::{
    activities,
    sources::{self, Origin},
    synced,
    value::{bool_or, opt_i64, opt_string},
};
use crate::{
    activity_type::ViewMode,
    analysis::effect_score,
    error::{AppError, AppResult},
    importer::metrics::activity_title,
};

/// A title, comment or effect score and when the user last changed it.
#[derive(Debug, Serialize, Deserialize)]
pub struct Said<T = String> {
    /// `None` if it was cleared.
    value: Option<T>,
    /// Unix seconds.
    changed: i64,
}

/// What the user said about an activity; `None` for what was never set.
#[derive(Debug, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Caption {
    source: String,
    /// The source's own ID.
    id: String,
    title: Option<Said>,
    comment: Option<Said>,
    effect_score: Option<Said<u8>>,
}

/// What the iPhone changed of an activity; what is missing stays.
#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Changes {
    title: Option<Said>,
    comment: Option<Said>,
    effect_score: Option<Said<u8>>,
}

/// Only spaces are no text.
fn text(value: Option<String>) -> Option<String> {
    value.filter(|text| !text.trim().is_empty())
}

/// Every activity the iPhone can know whose title, comment or effect score the user ever changed.
pub fn list(conn: &Connection) -> AppResult<Vec<Caption>> {
    let mut stmt = conn.prepare(
        "SELECT source, source_id, file_id, title, title_changed, title_cleared, comment,
            comment_changed, effect_score, effect_score_changed
         FROM activities
         WHERE COALESCE(title_changed, comment_changed, effect_score_changed) IS NOT NULL
            AND file_id <> '' ORDER BY id",
    )?;
    let captions = stmt.query_map([], |row| {
        let (source, id) = activities::origin_of(row)?;
        let said = |changed: Option<i64>, value: Option<String>| {
            changed.map(|changed| Said {
                value: text(value),
                changed,
            })
        };
        let title = match bool_or(row, "title_cleared", false)? {
            true => None,
            false => opt_string(row, "title")?,
        };
        Ok(Caption {
            source,
            id,
            title: said(opt_i64(row, "title_changed")?, title),
            comment: said(
                opt_i64(row, "comment_changed")?,
                opt_string(row, "comment")?,
            ),
            effect_score: match opt_i64(row, "effect_score_changed")? {
                Some(changed) => Some(Said {
                    value: row.get("effect_score")?,
                    changed,
                }),
                None => None,
            },
        })
    })?;
    Ok(captions.collect::<Result<_, _>>()?)
}

/// Takes over what was changed later on the iPhone. A cleared title becomes the one an import would
/// make up in this `language`: on the Mac every activity has one. The recording didn't change, so
/// neither does the time for that.
pub fn receive(
    conn: &Connection,
    origin: &Origin,
    changes: Changes,
    language: &str,
) -> AppResult<()> {
    for said in [&changes.title, &changes.comment].into_iter().flatten() {
        synced::checked_time(said.changed)?;
    }
    if let Some(said) = &changes.effect_score {
        synced::checked_time(said.changed)?;
        effect_score::check(said.value)?;
    }
    let activity = sources::by_origin_or_copy(conn, origin)?
        .ok_or_else(|| AppError::NotFound("activity".into()))?;
    let tx = conn.unchecked_transaction()?;
    let recorded = activities::changed_at(&tx, activity)?;
    let own = |row: &Row| {
        Ok((
            opt_i64(row, "title_changed")?,
            opt_i64(row, "comment_changed")?,
            opt_i64(row, "effect_score_changed")?,
        ))
    };
    let (title_changed, comment_changed, score_changed) = tx.query_row(
        "SELECT title_changed, comment_changed, effect_score_changed FROM activities WHERE id = ?1",
        [activity],
        own,
    )?;
    if let Some(Said { value, changed }) = changes.title.filter(|s| title_changed < Some(s.changed))
    {
        let title = text(value);
        let cleared = title.is_none();
        let title = match title {
            Some(title) => title,
            None => made_up_title(&tx, activity, language)?,
        };
        tx.execute(
            "UPDATE activities SET title = ?2, title_changed = ?3, title_cleared = ?4 WHERE id = ?1",
            params![activity, title, changed, cleared],
        )?;
    }
    if let Some(Said { value, changed }) = changes
        .comment
        .filter(|s| comment_changed < Some(s.changed))
    {
        tx.execute(
            "UPDATE activities SET comment = ?2, comment_changed = ?3 WHERE id = ?1",
            params![activity, text(value).unwrap_or_default(), changed],
        )?;
    }
    if let Some(Said { value, changed }) = changes
        .effect_score
        .filter(|s| score_changed < Some(s.changed))
    {
        tx.execute(
            "UPDATE activities SET effect_score = ?2, effect_score_changed = ?3 WHERE id = ?1",
            params![activity, value, changed],
        )?;
    }
    // Over what the trigger just noted.
    activities::set_changed_at(&tx, activity, recorded)?;
    tx.commit()?;
    Ok(())
}

fn made_up_title(conn: &Connection, activity: i64, language: &str) -> AppResult<String> {
    let (sport, start) = conn.query_row(
        "SELECT activity_type, date FROM activities WHERE id = ?1",
        [activity],
        |row| Ok((opt_string(row, "activity_type")?, opt_i64(row, "date")?)),
    )?;
    let start = chrono::DateTime::from_timestamp(start.unwrap_or(0), 0).unwrap_or_default();
    let view = ViewMode::from_activity_type(&sport.unwrap_or_default());
    Ok(activity_title(view, start, language))
}
