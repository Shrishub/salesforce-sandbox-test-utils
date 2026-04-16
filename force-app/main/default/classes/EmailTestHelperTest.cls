@isTest
private class EmailTestHelperTest {

    // ─── safeSendEmail() ────────────────────────────────────────────────

    @isTest
    static void testSafeSendEmailWithNullList() {
        EmailTestHelper.SafeResult r = EmailTestHelper.safeSendEmail(null);
        System.assertEquals('SENT', r.status);
        System.assertEquals(true, r.success);
    }

    @isTest
    static void testSafeSendEmailWithEmptyList() {
        EmailTestHelper.SafeResult r =
            EmailTestHelper.safeSendEmail(new List<Messaging.Email>());
        System.assertEquals('SENT', r.status);
        System.assertEquals(true, r.success);
    }

    @isTest
    static void testSafeSendEmailWithValidMessage() {
        Messaging.SingleEmailMessage msg = TestEmailContext.createTestEmail();

        Test.startTest();
        EmailTestHelper.SafeResult r =
            EmailTestHelper.safeSendEmail(new List<Messaging.Email>{ msg });
        Test.stopTest();

        // In sandbox: could be SENT or SUPPRESSED. In prod: SENT.
        // Either way it should be success=true (not ERROR).
        System.assertEquals(true, r.success,
            'Expected success but got: ' + r.status + ' — ' + r.message);
    }

    @isTest
    static void testSafeSendEmailWithAllOrNoneFalse() {
        Messaging.SingleEmailMessage msg = TestEmailContext.createTestEmail();

        Test.startTest();
        EmailTestHelper.SafeResult r =
            EmailTestHelper.safeSendEmail(new List<Messaging.Email>{ msg }, false);
        Test.stopTest();

        System.assertEquals(true, r.success,
            'Expected success but got: ' + r.status + ' — ' + r.message);
    }

    @isTest
    static void testSafeSendEmailBulk() {
        List<Messaging.Email> emails = new List<Messaging.Email>();
        for (Integer i = 0; i < 5; i++) {
            Messaging.SingleEmailMessage msg = TestEmailContext.createTestEmail();
            msg.setSubject('Bulk test ' + i);
            emails.add(msg);
        }

        Test.startTest();
        EmailTestHelper.SafeResult r = EmailTestHelper.safeSendEmail(emails);
        Test.stopTest();

        System.assertEquals(true, r.success,
            'Bulk send should succeed: ' + r.status + ' — ' + r.message);
    }

    // ─── executeSafely() ────────────────────────────────────────────────

    @isTest
    static void testExecuteSafelyWithSuccessfulCode() {
        Boolean result = EmailTestHelper.executeSafely(new TestExecutable());
        System.assertEquals(true, result);
    }

    @isTest
    static void testExecuteSafelyWithNonEmailException() {
        Boolean caughtExpected = false;
        try {
            EmailTestHelper.executeSafely(new DivideByZeroExecutable());
        } catch (Exception ex) {
            caughtExpected = true;
            // Non-email exceptions should propagate
            System.assert(ex.getMessage() != null);
        }
        System.assertEquals(true, caughtExpected,
            'Non-email exception should propagate through executeSafely');
    }

    @isTest
    static void testExecuteSafelyWithEmailSendingCode() {
        Test.startTest();
        Boolean result = EmailTestHelper.executeSafely(new EmailSendingExecutable());
        Test.stopTest();

        // Should always return true — either email sent or sandbox error was suppressed
        System.assertEquals(true, result);
    }

    // ─── assertEmailQueued() ────────────────────────────────────────────

    @isTest
    static void testAssertEmailQueuedWithZero() {
        // At the start of a test, invocations should be 0
        // In sandbox this is always fine; in prod, 0 expected = 0 actual = pass
        EmailTestHelper.assertEmailQueued(0);
    }

    @isTest
    static void testAssertEmailQueuedAfterSend() {
        Messaging.SingleEmailMessage msg = TestEmailContext.createTestEmail();

        Test.startTest();
        EmailTestHelper.safeSendEmail(new List<Messaging.Email>{ msg });

        // Don't assert exact count since sandbox may suppress.
        // Just verify the method doesn't throw.
        EmailTestHelper.assertEmailQueued();
        Test.stopTest();
    }

    @isTest
    static void testAssertEmailQueuedNoArg() {
        // Calling with no emails sent in sandbox should be suppressed
        // Calling in prod with no emails would fail — but we send one first
        Messaging.SingleEmailMessage msg = TestEmailContext.createTestEmail();
        Test.startTest();
        EmailTestHelper.safeSendEmail(new List<Messaging.Email>{ msg });
        EmailTestHelper.assertEmailQueued();
        Test.stopTest();
    }

    // ─── assertSafeResultOk() ───────────────────────────────────────────

    @isTest
    static void testAssertSafeResultOkWithSentResult() {
        EmailTestHelper.SafeResult r = new EmailTestHelper.SafeResult(
            'SENT', 'All good', true, null);
        EmailTestHelper.assertSafeResultOk(r);
    }

    @isTest
    static void testAssertSafeResultOkWithSuppressedResult() {
        EmailTestHelper.SafeResult r = new EmailTestHelper.SafeResult(
            'SUPPRESSED', 'Sandbox restriction', true, null);
        EmailTestHelper.assertSafeResultOk(r);
    }

    @isTest
    static void testAssertSafeResultOkWithErrorResultFails() {
        EmailTestHelper.SafeResult r = new EmailTestHelper.SafeResult(
            'ERROR', 'Bad template', false, null);
        Boolean caughtAssertionError = false;
        try {
            EmailTestHelper.assertSafeResultOk(r);
        } catch (Exception ex) {
            caughtAssertionError = true;
        }
        System.assertEquals(true, caughtAssertionError,
            'assertSafeResultOk should fail for ERROR results');
    }

    @isTest
    static void testAssertSafeResultOkWithNullFails() {
        Boolean caughtAssertionError = false;
        try {
            EmailTestHelper.assertSafeResultOk(null);
        } catch (Exception ex) {
            caughtAssertionError = true;
        }
        System.assertEquals(true, caughtAssertionError,
            'assertSafeResultOk should fail for null');
    }

    // ─── SafeResult properties ──────────────────────────────────────────

    @isTest
    static void testSafeResultProperties() {
        EmailTestHelper.SafeResult r = new EmailTestHelper.SafeResult(
            'SENT', 'test message', true, null);
        System.assertEquals('SENT', r.status);
        System.assertEquals('test message', r.message);
        System.assertEquals(true, r.success);
        System.assertEquals(null, r.sendResults);
    }

    // ─── Executable implementations for testing ─────────────────────────

    private class TestExecutable implements EmailTestHelper.Executable {
        public void execute() {
            // Simple no-op — simulates code that runs without error
            String s = 'hello';
        }
    }

    private class DivideByZeroExecutable implements EmailTestHelper.Executable {
        public void execute() {
            Integer i = 1 / 0;
        }
    }

    private class EmailSendingExecutable implements EmailTestHelper.Executable {
        public void execute() {
            Messaging.SingleEmailMessage msg = TestEmailContext.createTestEmail();
            EmailTestHelper.safeSendEmail(new List<Messaging.Email>{ msg });
        }
    }
}
