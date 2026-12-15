/**
 * Tests the fail-closed contact model switches.
 *
 * @author Kenneth Sørensen
 * @since 2026-11
 * @group Contact Model
 */
@IsTest
private class AAREG_ContactModelGateTest {
    @IsTest
    static void missingFlagIsOff() {
        AAREG_ContactModelTestDataFactory.setFlags(
            new Map<String, Boolean>{ AAREG_ContactModelGate.MASTER => true },
            null
        );

        System.Assert.isFalse(
            AAREG_ContactModelGate.isEnabled(AAREG_ContactModelGate.SHADOW_WRITE),
            'A missing flag record must mean off'
        );
    }

    @IsTest
    static void disabledFlagIsOff() {
        AAREG_ContactModelTestDataFactory.setShadowWrite(false);

        System.Assert.isFalse(
            AAREG_ContactModelGate.isEnabled(AAREG_ContactModelGate.SHADOW_WRITE),
            'A disabled flag must be off'
        );
    }

    /**
     * A disabled shared gate keeps enabled contact model flags off for a minimum-access user.
     *
     * @since 2026-12-15
     */
    @IsTest
    static void disabledMasterFlagKeepsEnabledChildFlagOffForMinimumAccessUser() {
        User minimumAccessUser = AAREG_ContactModelTestDataFactory.createMinimumAccessUser('MasterOff', null);
        AAREG_ContactModelTestDataFactory.setFlags(
            new Map<String, Boolean>{
                AAREG_ContactModelGate.MASTER => false,
                AAREG_ContactModelGate.SHADOW_WRITE => true
            },
            null
        );

        System.runAs(minimumAccessUser) {
            AAREG_ContactModelGate.FlagStatus status = AAREG_ContactModelGate.describe(
                AAREG_ContactModelGate.SHADOW_WRITE
            );
            System.Assert.isFalse(
                AAREG_ContactModelGate.isEnabled(AAREG_ContactModelGate.SHADOW_WRITE),
                'The shared gate must override an enabled child flag'
            );
            System.Assert.isTrue(status.enabledInOrg, 'The child flag remains configured as enabled');
            System.Assert.isFalse(status.activeForCurrentUser, 'The shared gate controls effective status');
        }
    }

    /**
     * A missing shared gate keeps enabled contact model flags off for a minimum-access user.
     *
     * @since 2026-12-15
     */
    @IsTest
    static void missingMasterFlagKeepsEnabledChildFlagOffForMinimumAccessUser() {
        User minimumAccessUser = AAREG_ContactModelTestDataFactory.createMinimumAccessUser('MasterMissing', null);
        AAREG_ContactModelTestDataFactory.setFlags(
            new Map<String, Boolean>{ AAREG_ContactModelGate.SHADOW_WRITE => true },
            null
        );

        System.runAs(minimumAccessUser) {
            System.Assert.isFalse(
                AAREG_ContactModelGate.isEnabled(AAREG_ContactModelGate.SHADOW_WRITE),
                'A missing shared gate must fail closed'
            );
        }
    }

    @IsTest
    static void enabledGlobalFlagIsOnForMinimumAccessUser() {
        User minimumAccessUser = AAREG_ContactModelTestDataFactory.createMinimumAccessUser('Global', null);
        AAREG_ContactModelTestDataFactory.setShadowWrite(true);

        System.runAs(minimumAccessUser) {
            System.Assert.isTrue(
                AAREG_ContactModelGate.isEnabled(AAREG_ContactModelGate.SHADOW_WRITE),
                'An enabled flag without permission requirement is on for everyone'
            );
        }
    }

    @IsTest
    static void pilotFlagIsOffForUserOutsidePilot() {
        User minimumAccessUser = AAREG_ContactModelTestDataFactory.createMinimumAccessUser('Outside', null);
        setPilotFlag();

        System.runAs(minimumAccessUser) {
            System.Assert.isFalse(
                AAREG_ContactModelGate.isEnabled(AAREG_ContactModelGate.ORG_SELECTOR),
                'A pilot flag must be off for users without the pilot permission'
            );
        }
    }

    @IsTest
    static void pilotFlagIsOnForPilotUser() {
        User pilotUser = AAREG_ContactModelTestDataFactory.createMinimumAccessUser('Pilot', 'AAREG_ContactModel_Pilot');
        setPilotFlag();

        System.runAs(pilotUser) {
            System.Assert.isTrue(
                AAREG_ContactModelGate.isEnabled(AAREG_ContactModelGate.ORG_SELECTOR),
                'A pilot flag must be on for users with the pilot permission'
            );
        }
    }

    @IsTest
    static void describeAllListsEveryFlagInRolloutOrder() {
        AAREG_ContactModelTestDataFactory.setShadowWrite(true);

        List<AAREG_ContactModelGate.FlagStatus> statuses = AAREG_ContactModelGate.describeAll();

        System.Assert.areEqual(AAREG_ContactModelGate.ALL_FLAGS.size(), statuses.size(), 'Every flag is described');
        System.Assert.areEqual(AAREG_ContactModelGate.MASTER, statuses[0].name, 'The shared gate comes first');
        System.Assert.isTrue(statuses[0].activeForCurrentUser, 'The shared gate is active');
        System.Assert.areEqual(AAREG_ContactModelGate.SHADOW_WRITE, statuses[1].name, 'Shadow write follows');
        System.Assert.isTrue(statuses[1].activeForCurrentUser, 'Shadow write is active');
        System.Assert.isFalse(statuses[2].exists, 'Flags without records are reported as missing');
    }

    private static void setPilotFlag() {
        AAREG_ContactModelTestDataFactory.setFlags(
            new Map<String, Boolean>{
                AAREG_ContactModelGate.MASTER => true,
                AAREG_ContactModelGate.ORG_SELECTOR => true
            },
            new Map<String, String>{ AAREG_ContactModelGate.ORG_SELECTOR => 'AAREG_ContactModelPilot' }
        );
    }
}
