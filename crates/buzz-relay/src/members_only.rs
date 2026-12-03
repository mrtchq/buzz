//! Effective members-only admission: the deployment-wide floor, or the
//! community's own setting.

use buzz_core::{CommunityId, TenantContext};

use crate::state::AppState;

/// Whether `tenant`'s community admits only roster members. Reads the
/// host-leased policy snapshot, falling back to the writer on a miss.
pub(crate) async fn for_tenant(state: &AppState, tenant: &TenantContext) -> Result<bool, String> {
    if state.config.require_relay_membership {
        return Ok(true);
    }
    if let Ok(Some(policy)) = crate::nip_fi_policy::cached_lookup(state, tenant.host()).await {
        if policy.community_id == *tenant.community().as_uuid() {
            return Ok(policy.require_relay_membership);
        }
    }
    authoritative(state, tenant.community()).await
}

/// Writer read, never a cache. An inactive community fails closed.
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
        .map(|policy| policy.is_none_or(|policy| policy.require_relay_membership))
        .map_err(|e| format!("community membership policy read failed: {e}"))
}
