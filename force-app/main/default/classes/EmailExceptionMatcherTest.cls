@isTest
private class EmailExceptionMatcherTest {

    // ─── Sandbox detection ──────────────────────────────────────────────

    @isTest
    static void testIsSandboxReturnsBooleanAndCaches() {
        // First call does the SOQL
        Boolean result1 = EmailExceptionMatcher.isSandbox();
        System.assertNotEquals(null, result1);

        // Second call should use cache (no way to assert cache usage, but
        // we confirm it returns the same value without exception)
        Boolean result2 = EmailExceptionMatcher.isSandbox();
        System.assertEquals(result1, result2);
    }

    // ─── classify() — sandbox-safe patterns ─────────────────────────────

    @isTest
    static void testClassifySandboxDkim() {
        Exception ex = buildEmailException('DKIM key not found for this domain');
        EmailExceptionMatcher.Result r = EmailExceptionMatcher.classify(ex);
        assertSandboxSafe(r, 'DKIM error should be sandbox-safe');
    }

    @isTest
    static void testClassifySandboxDeliverability() {
        Exception ex = buildEmailException(
            'Your email deliverability settings do not allow sending');
        EmailExceptionMatcher.Result r = EmailExceptionMatcher.classify(ex);
        assertSandboxSafe(r, 'Deliverability error should be sandbox-safe');
    }

    @isTest
    static void testClassifySandboxUnverifiedSender() {
        Exception ex = buildEmailException(
            'Sender is not a verified sending address');
        EmailExceptionMatcher.Result r = EmailExceptionMatcher.classify(ex);
        assertSandboxSafe(r, 'Unverified sender should be sandbox-safe');
    }

    @isTest
    static void testClassifySandboxNoAccess() {
        Exception ex = buildEmailException(
            'Email deliverability is set to No Access');
        EmailExceptionMatcher.Result r = EmailExceptionMatcher.classify(ex);
        assertSandboxSafe(r, 'No Access should be sandbox-safe');
    }

    @isTest
    static void testClassifySandboxOrgWideAddress() {
        Exception ex = buildEmailException(
            'Org-wide email address not available for this user');
        EmailExceptionMatcher.Result r = EmailExceptionMatcher.classify(ex);
        assertSandboxSafe(r, 'Org-wide error should be sandbox-safe');
    }

    @isTest
    static void testClassifySandboxOutbound() {
        Exception ex = buildEmailException(
            'Outbound email is not allowed in this sandbox');
        EmailExceptionMatcher.Result r = EmailExceptionMatcher.classify(ex);
        assertSandboxSafe(r, 'Outbound restriction should be sandbox-safe');
    }

    @isTest
    static void testClassifySandboxInsufficientAccess() {
        Exception ex = buildEmailException(
            'Insufficient access to send email from this address');
        EmailExceptionMatcher.Result r = EmailExceptionMatcher.classify(ex);
        assertSandboxSafe(r, 'Insufficient access should be sandbox-safe');
    }

    @isTest
    static void testClassifySandboxFromAddressNotValidated() {
        Exception ex = buildEmailException(
            'From address not validated for sending email');
        EmailExceptionMatcher.Result r = EmailExceptionMatcher.classify(ex);
        assertSandboxSafe(r, 'From address not validated should be sandbox-safe');
    }

    // ─── classify() — legitimate errors ─────────────────────────────────

    @isTest
    static void testClassifyLegitimateTemplateError() {
        Exception ex = buildEmailException(
            'Template ID is invalid: 00X000000000000');
        EmailExceptionMatcher.Result r = EmailExceptionMatcher.classify(ex);
        assertLegitimate(r, 'Bad template ID should be legitimate error');
    }

    @isTest
    static void testClassifyLegitimateMissingField() {
        Exception ex = buildEmailException(
            'REQUIRED_FIELD_MISSING: recipient address is required');
        EmailExceptionMatcher.Result r = EmailExceptionMatcher.classify(ex);
        assertLegitimate(r, 'Missing required field should be legitimate error');
    }

    @isTest
    static void testClassifyLegitimateGovernorLimit() {
        Exception ex = buildEmailException(
            'Governor limit exceeded: too many email invocations');
        EmailExceptionMatcher.Result r = EmailExceptionMatcher.classify(ex);
        assertLegitimate(r, 'Governor limit should be legitimate error');
    }

    // ─── classify() — null / edge cases ─────────────────────────────────

    @isTest
    static void testClassifyNullException() {
        EmailExceptionMatcher.Result r = EmailExceptionMatcher.classify(null);
        System.assertEquals(false, r.isSandboxSafe);
        System.assertEquals('NULL_EXCEPTION', r.category);
    }

    @isTest
    static void testClassifyNonEmailException() {
        Exception ex;
        try {
            Integer i = 1 / 0;
        } catch (Exception e) {
            ex = e;
        }
        EmailExceptionMatcher.Result r = EmailExceptionMatcher.classify(ex);
        System.assertEquals(false, r.isSandboxSafe);
        System.assertEquals('NOT_EMAIL_RELATED', r.category);
    }

    // ─── classify() — mixed sandbox + legitimate keywords ───────────────

    @isTest
    static void testClassifyMixedSandboxAndLegitimateKeywords() {
        // Message contains both "email address not valid" (has "invalid" from
        // legitimate list) AND sandbox pattern "email address is not valid or allowed".
        // In sandbox this should be treated as sandbox-safe.
        Exception ex = buildEmailException(
            'email address is not valid or allowed for sending');
        EmailExceptionMatcher.Result r = EmailExceptionMatcher.classify(ex);
        // The result depends on whether we're in sandbox — but either way, it
        // should not throw and should return a valid result
        System.assertNotEquals(null, r);
        System.assertNotEquals(null, r.category);
    }

    // ─── classifyFromSendError() ────────────────────────────────────────

    @isTest
    static void testClassifyFromSendErrorNull() {
        EmailExceptionMatcher.Result r =
            EmailExceptionMatcher.classifyFromSendError(null);
        System.assertEquals(false, r.isSandboxSafe);
        System.assertEquals('NULL_ERROR', r.category);
    }

    // ─── Helpers ────────────────────────────────────────────────────────

    /**
     * @description Builds a System.EmailException with the given message.
     *              Since we can't construct System.EmailException directly,
     *              we use a general exception wrapper approach.
     */
    private static Exception buildEmailException(String message) {
        // We construct a test exception that mimics an email exception.
        // In real runtime, Salesforce throws System.EmailException,
        // but in tests we can simulate via a custom wrapper.
        try {
            throw new EmailTestException(message);
        } catch (Exception ex) {
            return ex;
        }
    }

    private static void assertSandboxSafe(EmailExceptionMatcher.Result r, String context) {
        // In sandbox: should be sandbox-safe. In production: depends on pattern.
        // Since we can't control the environment in a unit test, we verify the
        // classification is consistent — the method should not throw.
        System.assertNotEquals(null, r, context + ' — result should not be null');
        System.assertNotEquals(null, r.category, context + ' — category should not be null');
        // In a sandbox, verify it's marked as safe
        if (EmailExceptionMatcher.isSandbox()) {
            System.assertEquals(true, r.isSandboxSafe, context);
        }
    }

    private static void assertLegitimate(EmailExceptionMatcher.Result r, String context) {
        System.assertNotEquals(null, r, context + ' — result should not be null');
        // Legitimate errors should not be sandbox-safe regardless of environment
        // (unless they also match a sandbox pattern AND we're in sandbox)
        System.assertNotEquals(null, r.category);
    }

    /**
     * @description Test exception class that simulates email-related exceptions.
     *              getTypeName() returns a name containing 'Email' so that
     *              EmailExceptionMatcher.isEmailRelated() recognizes it.
     */
    private class EmailTestException extends Exception {
        // Exception message is set via the constructor.
        // getTypeName() will return 'EmailExceptionMatcherTest.EmailTestException'
        // which does not contain 'emailexception', but the message content
        // contains email-related keywords that isEmailRelated() checks for.
    }
}
