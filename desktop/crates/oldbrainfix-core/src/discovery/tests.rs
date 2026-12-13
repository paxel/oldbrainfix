use super::*;

#[test]
fn the_record_carries_the_device_id_and_nothing_else() -> Result<()> {
    let info = service_info("3f9a0c1d2e4b5a6c", 45231)?;
    assert_eq!(info.get_type(), SERVICE_TYPE);
    assert_eq!(
        info.get_fullname(),
        "3f9a0c1d2e4b5a6c._oldbrainfix._tcp.local."
    );
    assert_eq!(info.get_hostname(), "3f9a0c1d2e4b5a6c.local.");
    assert_eq!(info.get_port(), 45231);
    assert_eq!(info.get_properties().len(), 1);
    assert_eq!(info.get_property_val_str(ID_KEY), Some("3f9a0c1d2e4b5a6c"));
    assert!(info.get_addresses().is_empty(), "filled in as they come");
    Ok(())
}

#[test]
fn a_paired_host_is_found_by_its_id_at_each_address_until_it_leaves() -> Result<()> {
    let record = |id: &str, addresses: &str, port: u16| -> Result<ServiceEvent> {
        let info = ServiceInfo::new(
            SERVICE_TYPE,
            id,
            &format!("{id}.local."),
            addresses,
            port,
            &[(ID_KEY, id)][..],
        )
        .map_err(|e| Error::Invalid(e.to_string()))?;
        Ok(ServiceEvent::ServiceResolved(Box::new(
            info.as_resolved_service(),
        )))
    };
    let mut found = Found::default();
    found.take(record("desk", "172.17.0.1,192.168.1.20", 45231)?);
    found.take(record("phone", "192.168.1.30", 41000)?);
    // The home network's address first, the bridge's after it.
    assert_eq!(
        found.at("desk"),
        [
            ("192.168.1.20".to_string(), 45231),
            ("172.17.0.1".to_string(), 45231)
        ]
    );
    assert_eq!(found.at("pad"), []);
    found.take(ServiceEvent::ServiceRemoved(
        SERVICE_TYPE.to_string(),
        "desk._oldbrainfix._tcp.local.".to_string(),
    ));
    assert_eq!(found.at("desk"), []);
    assert_eq!(found.at("phone"), [("192.168.1.30".to_string(), 41000)]);
    Ok(())
}
