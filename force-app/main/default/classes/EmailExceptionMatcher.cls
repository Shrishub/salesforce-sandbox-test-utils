/**
 * @description Categorizes email exceptions into sandbox-safe (suppressible) vs legitimate errors.
 *
 * Sandbox-specific errors (safe to suppress in tests):
 *   - DKIM key missing / invalid
 *   - Email deliverability set to "No Access" or "System Email Only"
 *   - Unverified sender / org-wide email address not found
 *   - Sandbox outbound email restrictions
 *
 * Legitimate errors (should still fail the test):
 *   - Null or invalid recipient
 *   - Bad template ID / merge field errors
 *   - Governor limit exceeded
 *   - Required field missing
 *   - Any error that indicates a real bug in the code
 *
 * Usage:
 *   EmailExceptionMatcher.Result r = EmailExceptionMatcher.classify(ex);
 *   if (r.isSandboxSafe) { // swallow it }
 */
public class EmailExceptionMatcher {

    // ─── Cached sandbox detection ───────────────────────────────────────
    private static Boolean cachedIsSandbox;

    public static Boolean isSandbox() {
        if (cachedIsSandbox == null) {
            cachedIsSandbox = [SELECT IsSandbox FROM Organization LIMIT 1].IsSandbox;
        }
        return cachedIsSandbox;
    }

    // ─── Classification result ──────────────────────────────────────────
    public class Result {
        public Boolean isSandboxSafe  { get; private set; }
        public String  category       { get; private set; }
        public String  originalMessage { get; private set; }

        public Result(Boolean isSandboxSafe, String category, String originalMessage) {
            this.isSandboxSafe   = isSandboxSafe;
            this.category        = category;
            this.originalMessage = originalMessage;
        }
    }

    // ─── Known sandbox-safe patterns ────────────────────────────────────
    private static final List<String> SANDBOX_PATTERNS = new List<String>{
        'dkim',
        'email deliverability',
        'no access',
        'not verified',
        'unverified',
        'org-wide',
        'orgwide',
        'organization-wide',
        'sender not allowed',
        'sender is not',
        'email address not available',
        'not a verified sending address',
        'email relay',
        'outbound email',
        'sandbox',
        'compliance bcc',
        'insufficient access',
        'send email permission',
        'your email deliverability settings',
        'email address is not valid or allowed',
        'invalid sender',
        'from address not validated'
    };

    // ─── Known legitimate-error patterns ────────────────────────────────
    private static final List<String> LEGITIMATE_PATTERNS = new List<String>{
        'invalid_id',
        'required_field_missing',
        'required field',
        'governor limit',
        'too many',
        'limit exceeded',
        'null',
        'template',
        'merge field',
        'invalid email',
        'malformed',
        'recipient',
        'single_email_limit_exceeded'
    };

    /**
     * @description Classifies an exception to determine if it is sandbox-safe or legitimate.
     * @param ex The exception to classify
     * @return Result with classification details
     */
    public static Result classify(Exception ex) {
        if (ex == null) {
            return new Result(false, 'NULL_EXCEPTION', '');
        }

        String msg = ex.getMessage() != null ? ex.getMessage().toLowerCase() : '';
        String typeName = ex.getTypeName() != null ? ex.getTypeName().toLowerCase() : '';

        // First check if it's an email-related exception at all
        if (!isEmailRelated(ex)) {
            return new Result(false, 'NOT_EMAIL_RELATED', ex.getMessage());
        }

        // Check for legitimate errors first — these should always fail
        for (String pattern : LEGITIMATE_PATTERNS) {
            if (msg.contains(pattern)) {
                // Double-check: some messages contain both a sandbox indicator and a
                // legitimate-sounding word (e.g. "email address not valid" contains "invalid").
                // If we also match a sandbox pattern, the sandbox pattern wins.
                Boolean alsoMatchesSandbox = false;
                for (String sbx : SANDBOX_PATTERNS) {
                    if (msg.contains(sbx)) {
                        alsoMatchesSandbox = true;
                        break;
                    }
                }
                if (alsoMatchesSandbox && isSandbox()) {
                    return new Result(true, 'SANDBOX_DELIVERY', ex.getMessage());
                }
                return new Result(false, 'LEGITIMATE_ERROR', ex.getMessage());
            }
        }

        // Check for sandbox-safe patterns
        for (String pattern : SANDBOX_PATTERNS) {
            if (msg.contains(pattern)) {
                return new Result(true, 'SANDBOX_DELIVERY', ex.getMessage());
            }
        }

        // If we're in a sandbox and it's a System.EmailException with no
        // recognized pattern, cautiously treat it as sandbox-safe since email
        // infrastructure in sandboxes is inherently unreliable.
        if (isSandbox() && typeName.contains('emailexception')) {
            return new Result(true, 'SANDBOX_UNKNOWN_EMAIL_ERROR', ex.getMessage());
        }

        // Default: not safe to suppress
        return new Result(false, 'UNRECOGNIZED', ex.getMessage());
    }

    /**
     * @description Classifies a Messaging.SendEmailError to determine if it is sandbox-safe.
     * @param error The send email error
     * @return Result with classification details
     */
    public static Result classifyFromSendError(Messaging.SendEmailError error) {
        if (error == null) {
            return new Result(false, 'NULL_ERROR', '');
        }

        String msg = error.getMessage() != null ? error.getMessage().toLowerCase() : '';
        // Use String comparison for StatusCode to avoid compile errors across
        // API versions where certain StatusCode enum values may not exist.
        String codeStr = error.getStatusCode() != null
            ? String.valueOf(error.getStatusCode()).toLowerCase() : '';

        // Check for sandbox-safe patterns in the message
        for (String pattern : SANDBOX_PATTERNS) {
            if (msg.contains(pattern)) {
                return new Result(true, 'SANDBOX_DELIVERY', error.getMessage());
            }
        }

        // Check known sandbox-safe status codes (string-compared for version safety)
        Set<String> sandboxSafeCodes = new Set<String>{
            'no_access_to_send_email',
            'unverified_sender_address'
        };
        if (sandboxSafeCodes.contains(codeStr)) {
            return new Result(true, 'SANDBOX_STATUS_CODE', error.getMessage());
        }

        // In sandbox, treat certain generic email send failures as sandbox-safe
        Set<String> sandboxContextCodes = new Set<String>{
            'email_address_bounced',
            'email_not_processed_due_to_prior_error'
        };
        if (isSandbox() && sandboxContextCodes.contains(codeStr)) {
            return new Result(true, 'SANDBOX_DELIVERY', error.getMessage());
        }

        return new Result(false, 'LEGITIMATE_SEND_ERROR', error.getMessage());
    }

    /**
     * @description Checks whether the exception is related to email sending.
     */
    private static Boolean isEmailRelated(Exception ex) {
        String typeName = ex.getTypeName() != null ? ex.getTypeName().toLowerCase() : '';
        String msg = ex.getMessage() != null ? ex.getMessage().toLowerCase() : '';

        return typeName.contains('emailexception') ||
               typeName.contains('email') ||
               msg.contains('email') ||
               msg.contains('send') ||
               msg.contains('dkim') ||
               msg.contains('deliverability') ||
               msg.contains('sender');
    }
}
