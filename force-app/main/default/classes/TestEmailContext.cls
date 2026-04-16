/**
 * @description Test setup utility that provides safe email sender addresses
 * regardless of environment. Handles the common problem where test classes
 * use hardcoded OrgWideEmailAddress records that don't exist in sandbox.
 *
 * Usage:
 *   // Instead of hardcoding an org-wide email address ID:
 *   String safeAddr = TestEmailContext.getTestSafeEmailAddress();
 *   Id oweaId = TestEmailContext.getOrgWideEmailAddressId('noreply@mycompany.com');
 *
 * All SOQL results are cached — safe to call repeatedly in bulk test methods.
 */
public class TestEmailContext {

    // ─── Cached data ────────────────────────────────────────────────────
    private static List<OrgWideEmailAddress> cachedOwea;
    private static Map<String, Id> oweaByAddress;
    private static String cachedSafeEmail;
    private static User cachedCurrentUser;

    /**
     * @description Returns a valid email address that can be used as a sender
     *              in the current environment. Priority order:
     *              1. First available OrgWideEmailAddress (if any exist)
     *              2. Current running user's email address
     *              This never returns null.
     * @return A valid email address string
     */
    public static String getTestSafeEmailAddress() {
        if (cachedSafeEmail != null) {
            return cachedSafeEmail;
        }

        // Try org-wide email addresses first
        List<OrgWideEmailAddress> addresses = getAllOrgWideEmailAddresses();
        if (!addresses.isEmpty()) {
            cachedSafeEmail = addresses[0].Address;
            return cachedSafeEmail;
        }

        // Fall back to current user's email
        cachedSafeEmail = getCurrentUser().Email;
        return cachedSafeEmail;
    }

    /**
     * @description Returns the Id of a specific OrgWideEmailAddress by address.
     *              If the address is not found (common in sandbox), returns null
     *              rather than throwing an exception.
     * @param emailAddress The email address to look up (case-insensitive)
     * @return The OrgWideEmailAddress Id, or null if not found
     */
    public static Id getOrgWideEmailAddressId(String emailAddress) {
        if (emailAddress == null) {
            return null;
        }
        buildOweaMap();
        return oweaByAddress.get(emailAddress.toLowerCase());
    }

    /**
     * @description Returns the Id of any available OrgWideEmailAddress.
     *              Tries the preferred address first; if not found, returns
     *              the first available one. Returns null if none exist.
     * @param preferredAddress The preferred email address (case-insensitive)
     * @return An OrgWideEmailAddress Id, or null
     */
    public static Id getOrgWideEmailAddressIdWithFallback(String preferredAddress) {
        // Try preferred first
        Id preferred = getOrgWideEmailAddressId(preferredAddress);
        if (preferred != null) {
            return preferred;
        }

        // Fall back to any available
        List<OrgWideEmailAddress> addresses = getAllOrgWideEmailAddresses();
        if (!addresses.isEmpty()) {
            return addresses[0].Id;
        }

        return null;
    }

    /**
     * @description Checks whether a specific OrgWideEmailAddress exists.
     *              Useful for conditional test logic.
     * @param emailAddress The address to check (case-insensitive)
     * @return true if it exists in this org
     */
    public static Boolean orgWideEmailAddressExists(String emailAddress) {
        return getOrgWideEmailAddressId(emailAddress) != null;
    }

    /**
     * @description Returns all OrgWideEmailAddress records in the org. Cached.
     * @return List of OrgWideEmailAddress records (may be empty, never null)
     */
    public static List<OrgWideEmailAddress> getAllOrgWideEmailAddresses() {
        if (cachedOwea == null) {
            cachedOwea = [
                SELECT Id, Address, DisplayName, IsAllowAllProfiles
                FROM OrgWideEmailAddress
                ORDER BY Address
            ];
        }
        return cachedOwea;
    }

    /**
     * @description Configures a SingleEmailMessage with a safe sender.
     *              If the desired org-wide address exists, uses it.
     *              Otherwise falls back to current user as sender.
     *              This prevents test failures from missing OWEAs in sandbox.
     *
     * @param msg The email message to configure
     * @param preferredOweaAddress The preferred org-wide address
     * @return The same message, configured with a valid sender
     */
    public static Messaging.SingleEmailMessage setSafeSender(
        Messaging.SingleEmailMessage msg,
        String preferredOweaAddress
    ) {
        Id oweaId = getOrgWideEmailAddressIdWithFallback(preferredOweaAddress);

        if (oweaId != null) {
            msg.setOrgWideEmailAddressId(oweaId);
        }
        // If no OWEA exists, don't set one — Salesforce will use the running user
        return msg;
    }

    /**
     * @description Creates a minimal SingleEmailMessage suitable for testing.
     *              Uses a safe sender and the running user as recipient.
     * @return A ready-to-send test email message
     */
    public static Messaging.SingleEmailMessage createTestEmail() {
        Messaging.SingleEmailMessage msg = new Messaging.SingleEmailMessage();
        msg.setToAddresses(new List<String>{ getCurrentUser().Email });
        msg.setSubject('Test Email - ' + DateTime.now().format());
        msg.setPlainTextBody('Automated test email');
        msg.setSaveAsActivity(false);
        return msg;
    }

    // ─── Private helpers ────────────────────────────────────────────────

    private static void buildOweaMap() {
        if (oweaByAddress != null) {
            return;
        }
        oweaByAddress = new Map<String, Id>();
        for (OrgWideEmailAddress owea : getAllOrgWideEmailAddresses()) {
            oweaByAddress.put(owea.Address.toLowerCase(), owea.Id);
        }
    }

    private static User getCurrentUser() {
        if (cachedCurrentUser == null) {
            cachedCurrentUser = [
                SELECT Id, Email
                FROM User
                WHERE Id = :UserInfo.getUserId()
                LIMIT 1
            ];
        }
        return cachedCurrentUser;
    }
}
