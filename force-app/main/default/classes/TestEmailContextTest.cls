@isTest
private class TestEmailContextTest {

    // ─── getTestSafeEmailAddress() ──────────────────────────────────────

    @isTest
    static void testGetTestSafeEmailAddressReturnsValue() {
        String addr = TestEmailContext.getTestSafeEmailAddress();
        System.assertNotEquals(null, addr, 'Should always return an email address');
        System.assert(addr.contains('@'), 'Should be a valid email format');
    }

    @isTest
    static void testGetTestSafeEmailAddressCaches() {
        String addr1 = TestEmailContext.getTestSafeEmailAddress();
        String addr2 = TestEmailContext.getTestSafeEmailAddress();
        System.assertEquals(addr1, addr2, 'Repeated calls should return same cached value');
    }

    // ─── getOrgWideEmailAddressId() ─────────────────────────────────────

    @isTest
    static void testGetOrgWideEmailAddressIdNull() {
        Id result = TestEmailContext.getOrgWideEmailAddressId(null);
        System.assertEquals(null, result, 'Null input should return null');
    }

    @isTest
    static void testGetOrgWideEmailAddressIdNonExistent() {
        Id result = TestEmailContext.getOrgWideEmailAddressId(
            'definitely-does-not-exist-abc123@example.invalid');
        System.assertEquals(null, result, 'Non-existent address should return null');
    }

    @isTest
    static void testGetOrgWideEmailAddressIdExisting() {
        List<OrgWideEmailAddress> oweas =
            TestEmailContext.getAllOrgWideEmailAddresses();
        if (oweas.isEmpty()) {
            // No org-wide addresses in this org — skip
            return;
        }
        String addr = oweas[0].Address;
        Id result = TestEmailContext.getOrgWideEmailAddressId(addr);
        System.assertEquals(oweas[0].Id, result);
    }

    // ─── getOrgWideEmailAddressIdWithFallback() ─────────────────────────

    @isTest
    static void testGetOrgWideEmailAddressIdWithFallbackNonExistent() {
        Id result = TestEmailContext.getOrgWideEmailAddressIdWithFallback(
            'definitely-does-not-exist-xyz@example.invalid');

        List<OrgWideEmailAddress> oweas =
            TestEmailContext.getAllOrgWideEmailAddresses();
        if (oweas.isEmpty()) {
            System.assertEquals(null, result, 'No OWEAs exist, should return null');
        } else {
            System.assertNotEquals(null, result,
                'Should fall back to first available OWEA');
        }
    }

    // ─── orgWideEmailAddressExists() ────────────────────────────────────

    @isTest
    static void testOrgWideEmailAddressExistsFalse() {
        Boolean exists = TestEmailContext.orgWideEmailAddressExists(
            'definitely-fake@example.invalid');
        System.assertEquals(false, exists);
    }

    @isTest
    static void testOrgWideEmailAddressExistsTrue() {
        List<OrgWideEmailAddress> oweas =
            TestEmailContext.getAllOrgWideEmailAddresses();
        if (oweas.isEmpty()) {
            return;
        }
        Boolean exists = TestEmailContext.orgWideEmailAddressExists(
            oweas[0].Address);
        System.assertEquals(true, exists);
    }

    // ─── getAllOrgWideEmailAddresses() ───────────────────────────────────

    @isTest
    static void testGetAllOrgWideEmailAddressesNotNull() {
        List<OrgWideEmailAddress> result =
            TestEmailContext.getAllOrgWideEmailAddresses();
        System.assertNotEquals(null, result, 'Should never return null');
    }

    @isTest
    static void testGetAllOrgWideEmailAddressesCaches() {
        List<OrgWideEmailAddress> r1 =
            TestEmailContext.getAllOrgWideEmailAddresses();
        List<OrgWideEmailAddress> r2 =
            TestEmailContext.getAllOrgWideEmailAddresses();
        System.assertEquals(r1.size(), r2.size(), 'Cached results should match');
    }

    // ─── setSafeSender() ────────────────────────────────────────────────

    @isTest
    static void testSetSafeSenderWithNonExistentAddress() {
        Messaging.SingleEmailMessage msg = new Messaging.SingleEmailMessage();
        msg.setToAddresses(new List<String>{ 'test@example.com' });
        msg.setSubject('Test');
        msg.setPlainTextBody('Body');

        Messaging.SingleEmailMessage result =
            TestEmailContext.setSafeSender(msg, 'nonexistent@example.invalid');

        // Should not throw — just configures whatever is available
        System.assertNotEquals(null, result);
    }

    @isTest
    static void testSetSafeSenderWithExistingAddress() {
        List<OrgWideEmailAddress> oweas =
            TestEmailContext.getAllOrgWideEmailAddresses();
        if (oweas.isEmpty()) {
            return;
        }

        Messaging.SingleEmailMessage msg = new Messaging.SingleEmailMessage();
        msg.setToAddresses(new List<String>{ 'test@example.com' });
        msg.setSubject('Test');
        msg.setPlainTextBody('Body');

        Messaging.SingleEmailMessage result =
            TestEmailContext.setSafeSender(msg, oweas[0].Address);
        System.assertNotEquals(null, result);
    }

    // ─── createTestEmail() ──────────────────────────────────────────────

    @isTest
    static void testCreateTestEmail() {
        Messaging.SingleEmailMessage msg = TestEmailContext.createTestEmail();
        System.assertNotEquals(null, msg, 'Should return a configured message');
    }

    @isTest
    static void testCreateTestEmailCanBeSentSafely() {
        Messaging.SingleEmailMessage msg = TestEmailContext.createTestEmail();

        Test.startTest();
        EmailTestHelper.SafeResult r =
            EmailTestHelper.safeSendEmail(new List<Messaging.Email>{ msg });
        Test.stopTest();

        System.assertEquals(true, r.success,
            'Test email should send or be suppressed: ' + r.message);
    }
}
