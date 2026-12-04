//! Effective members-only admission: the deployment-wide floor, or the
//! community's own setting.

use buzz_core::{CommunityId, TenantContext};

use crate::state::AppState;

/// Whether `tenant`'s community admits only roster members. Reads the
/// host-leased policy snapshot, falling back to the writer when the host
/// maps elsewhere.
pub(crate) async fn for_tenant(state: &AppState, tenant: &TenantContext) -> Result<bool, String> {
    if state.config.require_relay_membership {
        return Ok(true);
    }
    match crate::nip_fi_policy::cached_lookup(state, tenant.host()).await {
        Ok(Some(policy)) if policy.community_id == *tenant.community().as_uuid() => {
            Ok(policy.require_relay_membership)
        }
        // A rebound or unmapped host is settled by the writer; a failed or
        // timed-out read fails closed without a second writer checkout.
        Ok(_) => authoritative(state, tenant.community()).await,
        Err(()) => Err("community membership policy unavailable".to_owned()),
    }
}

/// Writer read, never a cache. A community without an active row reads as
/// open, as before this setting: tenant binding refuses inactive hosts and
/// revalidation drops their sockets.
pub(crate) async fn authoritative(
    state: &AppState,
    community: CommunityId,
) -> Result<bool, String> {
    if state.config.require_relay_membership {
        return Ok(true);
    }
    state
        .db
        .community_auth_policy(community)
        .await
        .map(|policy| policy.is_some_and(|policy| policy.require_relay_membership))
        .map_err(|e| format!("community membership policy read failed: {e}"))
}
