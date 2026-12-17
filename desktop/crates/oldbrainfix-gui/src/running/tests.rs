use super::*;

fn ended(said: &str) -> Ended {
    Ended {
        id: JobId::Import,
        what: "job".into(),
        said: said.into(),
        goes_on: false,
    }
}

#[test]
fn the_stopped_jobs_are_listed_newest_first_and_at_most_ten() {
    let mut stopped = Stopped::default();
    for n in 0..12 {
        stopped.push(ended(&n.to_string()));
    }
    let said: Vec<&str> = stopped.list().iter().map(|e| e.said.as_str()).collect();
    assert_eq!(said.len(), MAX_ENDED);
    assert_eq!(said.first(), Some(&"11"));
    assert_eq!(said.last(), Some(&"2"));
}

/// Ann's store and Ben's Profile id, his card open at hers.
fn ann_and_ben() -> Result<(Store, String), Box<dyn std::error::Error>> {
    use oldbrainfix_core::{OwnProfile, SigningKey};
    let ann = Store::in_memory(Box::new(chrono::Utc::now), || {
        Ok(SigningKey::from_seed([1; 32]))
    })?;
    OwnProfile::new(&ann).apply_defaults("Device", None)?;
    OwnProfile::new(&ann).rename("Ann")?;
    let ben = Store::in_memory(Box::new(chrono::Utc::now), || {
        Ok(SigningKey::from_seed([2; 32]))
    })?;
    OwnProfile::new(&ben).apply_defaults("Device", None)?;
    OwnProfile::new(&ben).rename("Ben")?;
    ann.open_profile_card(&ben.profile_card(false)?.ok_or("his card")?, false)?;
    let ben_id = OwnProfile::new(&ben).get()?.ok_or("his Profile")?.id;
    Ok((ann, ben_id))
}

#[test]
fn the_shared_folder_is_named_by_its_shared_areas_and_their_people()
-> Result<(), Box<dyn std::error::Error>> {
    use oldbrainfix_core::offers::Transport;
    use oldbrainfix_core::shared::AreaRole;
    let t = L10n::new("en");
    let (ann, ben) = ann_and_ben()?;
    assert_eq!(sync_counterpart(&t, &ann, FOLDER)?, "Shared folder");
    let family = Places::new(&ann).add_area("Family")?;
    ann.share_area_with(&family.id, &ben, AreaRole::Member, Transport::Folder)?;
    assert_eq!(sync_counterpart(&t, &ann, FOLDER)?, "Family: Ben");
    Ok(())
}

#[test]
fn a_shared_area_that_travels_by_bundles_does_not_name_the_folder()
-> Result<(), Box<dyn std::error::Error>> {
    use oldbrainfix_core::offers::Transport;
    use oldbrainfix_core::shared::AreaRole;
    let t = L10n::new("en");
    let (ann, ben) = ann_and_ben()?;
    let family = Places::new(&ann).add_area("Family")?;
    ann.share_area_with(&family.id, &ben, AreaRole::Member, Transport::Bundle)?;
    assert_eq!(sync_counterpart(&t, &ann, FOLDER)?, "Shared folder");
    Ok(())
}
