@IsTest
private class TAG_SurveyXactMemberImportServiceTest {
    private static final String ORG_MATCHED = '999000101';
    private static final String ORG_NO_NAV_UNIT = '999000102';
    private static final String ORG_UNKNOWN = '999999999';

    private static final String KEY_NEW = 'KEYNEW000001';
    private static final String KEY_EXISTING = 'KEYEXISTING1';
    private static final String KEY_NO_ACCOUNT = 'KEYNOACCOUNT';
    private static final String KEY_NO_NAV_UNIT = 'KEYNONAVUNIT';

    // Routing rules from crm-platform-access-control: municipality 5607 (Vadsø) -> unit 2003,
    // municipality 1103 (Stavanger) -> unit 1191, postal code 4001 -> unit 1161.
    private static final String UNIT_VADSO = '2003';
    private static final String UNIT_STAVANGER_POSTAL = '1161';
    private static final String MUNICIPALITY_HEADER = 'respnokk;bedrnr;kommu_f;postnr_f\n';

    private static Integer campaignYear {
        get {
            return Date.today().year();
        }
    }

    @TestSetup
    static void setup() {
        NavUnit__c navUnit = new NavUnit__c(Name = 'NAV Testenhet', INT_UnitNumber__c = '1234');
        NavUnit__c vadso = new NavUnit__c(Name = 'NAV Vadsø', INT_UnitNumber__c = UNIT_VADSO);
        NavUnit__c stavanger = new NavUnit__c(Name = 'NAV Stavanger', INT_UnitNumber__c = UNIT_STAVANGER_POSTAL);
        insert new List<NavUnit__c>{ navUnit, vadso, stavanger };

        String campaignPrefix = 'BU ' + Date.today().year() + ' ';
        insert new List<CustomCampaign__c>{
            new CustomCampaign__c(
                Name = campaignPrefix + 'NAV Testenhet',
                NAV_Unit__c = navUnit.Id,
                Type__c = 'Bedriftsundersøkelse'
            ),
            new CustomCampaign__c(
                Name = campaignPrefix + 'NAV Vadsø',
                NAV_Unit__c = vadso.Id,
                Type__c = 'Bedriftsundersøkelse'
            ),
            new CustomCampaign__c(
                Name = campaignPrefix + 'NAV Stavanger',
                NAV_Unit__c = stavanger.Id,
                Type__c = 'Bedriftsundersøkelse'
            )
        };

        insert new List<Account>{
            new Account(Name = 'Matched', INT_OrganizationNumber__c = ORG_MATCHED, TAG_NavUnit__c = navUnit.Id),
            new Account(Name = 'No nav unit', INT_OrganizationNumber__c = ORG_NO_NAV_UNIT)
        };

        insertMissingQueues(new Set<String>{ 'queue_' + UNIT_VADSO, 'queue_' + UNIT_STAVANGER_POSTAL });
    }

    // The routing only returns a NAV unit when its queue exists.
    private static void insertMissingQueues(Set<String> developerNames) {
        for (Group existing : [
            SELECT DeveloperName
            FROM Group
            WHERE Type = 'Queue' AND DeveloperName IN :developerNames
        ]) {
            developerNames.remove(existing.DeveloperName);
        }
        List<Group> queues = new List<Group>();
        for (String developerName : developerNames) {
            queues.add(new Group(Name = developerName, DeveloperName = developerName, Type = 'Queue'));
        }
        insert queues;
    }

    private static Id navUnitId(String unitNumber) {
        return [SELECT Id FROM NavUnit__c WHERE INT_UnitNumber__c = :unitNumber].Id;
    }

    private static CustomCampaignMember__c memberByKey(String key) {
        return [SELECT NAV_Unit__c, CustomCampaign__r.NAV_Unit__c FROM CustomCampaignMember__c WHERE Key__c = :key];
    }

    @IsTest
    static void createsMemberForMatchedRespondent() {
        String csv = 'respnokk;bedrnr\n' + KEY_NEW + ';' + ORG_MATCHED + '\n';
        List<String> skipReasons = new List<String>();

        Test.startTest();
        TAG_SurveyXactMemberImportService.ImportResult result = TAG_SurveyXactMemberImportService.importFromCsv(
            csv,
            campaignYear,
            false,
            skipReasons
        );
        Test.stopTest();

        System.assertEquals(1, result.respondentsParsed, 'One respondent parsed');
        System.assertEquals(1, result.membersCreated, 'One member created');
        System.assertEquals(0, result.totalSkipped(), 'Nothing skipped');

        CustomCampaignMember__c member = [
            SELECT Key__c, Status__c, Campaign_type__c, Account__c, CustomCampaign__c, NAV_Unit__c
            FROM CustomCampaignMember__c
            WHERE Key__c = :KEY_NEW
        ];
        System.assertEquals('Ikke gjennomført', member.Status__c, 'Status is Ikke gjennomført');
        System.assertEquals('Bedriftsundersøkelse', member.Campaign_type__c, 'Campaign type is set');
        System.assertNotEquals(null, member.Account__c, 'Account is linked');
        System.assertNotEquals(null, member.CustomCampaign__c, 'Campaign is linked');
        System.assertNotEquals(null, member.NAV_Unit__c, 'NAV unit is set');
    }

    @IsTest
    static void skipsRespondentWithoutAccount() {
        String csv = 'respnokk;bedrnr\n' + KEY_NO_ACCOUNT + ';' + ORG_UNKNOWN + '\n';
        List<String> skipReasons = new List<String>();

        Test.startTest();
        TAG_SurveyXactMemberImportService.ImportResult result = TAG_SurveyXactMemberImportService.importFromCsv(
            csv,
            campaignYear,
            false,
            skipReasons
        );
        Test.stopTest();

        System.assertEquals(0, result.membersCreated, 'No member created');
        System.assertEquals(1, result.skippedNoAccount, 'Counted as missing account');
        System.assertEquals(1, skipReasons.size(), 'One skip reason logged');
        System.assert(skipReasons[0].contains(ORG_UNKNOWN), 'Reason names the organisation number');
    }

    @IsTest
    static void skipsAccountWithoutNavUnit() {
        String csv = 'respnokk;bedrnr\n' + KEY_NO_NAV_UNIT + ';' + ORG_NO_NAV_UNIT + '\n';
        List<String> skipReasons = new List<String>();

        Test.startTest();
        TAG_SurveyXactMemberImportService.ImportResult result = TAG_SurveyXactMemberImportService.importFromCsv(
            csv,
            campaignYear,
            false,
            skipReasons
        );
        Test.stopTest();

        System.assertEquals(0, result.membersCreated, 'No member created');
        System.assertEquals(1, result.skippedNoNavUnit, 'Counted as missing NAV unit');
    }

    @IsTest
    static void skipsExistingMemberByDefault() {
        String csv = 'respnokk;bedrnr\n' + KEY_EXISTING + ';' + ORG_MATCHED + '\n';
        List<String> skipReasons = new List<String>();

        insert new CustomCampaignMember__c(Key__c = KEY_EXISTING);

        Test.startTest();
        TAG_SurveyXactMemberImportService.ImportResult result = TAG_SurveyXactMemberImportService.importFromCsv(
            csv,
            campaignYear,
            false,
            skipReasons
        );
        Test.stopTest();

        System.assertEquals(0, result.membersCreated, 'No duplicate created');
        System.assertEquals(1, result.skippedExisting, 'Counted as already existing');
        System.assertEquals(
            1,
            [SELECT COUNT() FROM CustomCampaignMember__c WHERE Key__c = :KEY_EXISTING],
            'Still only one member with that key'
        );
    }

    @IsTest
    static void skipsRowWithoutKeyOrOrganizationNumber() {
        String csv = 'respnokk;bedrnr\n' + ';' + ORG_MATCHED + '\n' + KEY_NEW + ';\n';
        List<String> skipReasons = new List<String>();

        Test.startTest();
        TAG_SurveyXactMemberImportService.ImportResult result = TAG_SurveyXactMemberImportService.importFromCsv(
            csv,
            campaignYear,
            false,
            skipReasons
        );
        Test.stopTest();

        System.assertEquals(0, result.membersCreated, 'No member created');
        System.assertEquals(2, result.skippedInvalidRow, 'Both rows counted as invalid');
    }

    @IsTest
    static void skipsWhenNoCampaignForYear() {
        String csv = 'respnokk;bedrnr\n' + KEY_NEW + ';' + ORG_MATCHED + '\n';
        List<String> skipReasons = new List<String>();

        Test.startTest();
        TAG_SurveyXactMemberImportService.ImportResult result = TAG_SurveyXactMemberImportService.importFromCsv(
            csv,
            campaignYear + 5,
            false,
            skipReasons
        );
        Test.stopTest();

        System.assertEquals(0, result.membersCreated, 'No member created');
        System.assertEquals(1, result.skippedNoCampaign, 'Counted as missing campaign');
    }

    @IsTest
    static void handlesEmptyExport() {
        List<String> skipReasons = new List<String>();

        Test.startTest();
        TAG_SurveyXactMemberImportService.ImportResult result = TAG_SurveyXactMemberImportService.importFromCsv(
            'respnokk;bedrnr\n',
            campaignYear,
            false,
            skipReasons
        );
        Test.stopTest();

        System.assertEquals(0, result.respondentsParsed, 'No respondents parsed');
        System.assertEquals(0, result.membersCreated, 'Nothing created');
    }

    @IsTest
    static void createsMembersInBulk() {
        List<String> lines = new List<String>{ 'respnokk;bedrnr' };
        for (Integer i = 0; i < 200; i++) {
            lines.add('BULKKEY' + String.valueOf(i).leftPad(5, '0') + ';' + ORG_MATCHED);
        }
        List<String> skipReasons = new List<String>();

        Test.startTest();
        TAG_SurveyXactMemberImportService.ImportResult result = TAG_SurveyXactMemberImportService.importFromCsv(
            String.join(lines, '\n'),
            campaignYear,
            false,
            skipReasons
        );
        Test.stopTest();

        System.assertEquals(200, result.membersCreated, 'All members created in one DML statement');
    }

    @IsTest
    static void usesNavUnitFromPostalAddressMunicipality() {
        String csv = MUNICIPALITY_HEADER + KEY_NEW + ';' + ORG_MATCHED + ';5607;9800\n';
        List<String> warnings = new List<String>();

        Test.startTest();
        TAG_SurveyXactMemberImportService.ImportResult result = TAG_SurveyXactMemberImportService.importFromCsv(
            csv,
            campaignYear,
            false,
            warnings
        );
        Test.stopTest();

        System.assertEquals(1, result.membersCreated, 'One member created');
        System.assertEquals(0, result.navUnitFromAccount, 'Account NAV unit not used');
        System.assertEquals(1, result.navUnitDiffersFromAccount, 'Differs from the account NAV unit');
        System.assertEquals(0, warnings.size(), 'Nothing to warn about');

        CustomCampaignMember__c member = memberByKey(KEY_NEW);
        System.assertEquals(navUnitId(UNIT_VADSO), member.NAV_Unit__c, 'NAV unit from kommu_f');
        System.assertEquals(
            navUnitId(UNIT_VADSO),
            member.CustomCampaign__r.NAV_Unit__c,
            'Campaign belongs to the NAV unit from kommu_f'
        );
    }

    @IsTest
    static void postalCodeRuleTakesPrecedenceOverMunicipality() {
        String csv = MUNICIPALITY_HEADER + KEY_NEW + ';' + ORG_MATCHED + ';1103;4001\n';

        Test.startTest();
        TAG_SurveyXactMemberImportService.importFromCsv(csv, campaignYear, false, new List<String>());
        Test.stopTest();

        System.assertEquals(
            navUnitId(UNIT_STAVANGER_POSTAL),
            memberByKey(KEY_NEW).NAV_Unit__c,
            'NAV unit from postnr_f, not from the municipality rule'
        );
    }

    @IsTest
    static void fallsBackToAccountNavUnitWhenAddressGivesNoNavUnit() {
        String csv = MUNICIPALITY_HEADER + KEY_NEW + ';' + ORG_MATCHED + ';9999;9999\n';
        List<String> warnings = new List<String>();

        Test.startTest();
        TAG_SurveyXactMemberImportService.ImportResult result = TAG_SurveyXactMemberImportService.importFromCsv(
            csv,
            campaignYear,
            false,
            warnings
        );
        Test.stopTest();

        System.assertEquals(1, result.membersCreated, 'Member still created');
        System.assertEquals(1, result.navUnitFromAccount, 'Counted as account NAV unit fallback');
        System.assertEquals(1, warnings.size(), 'Fallback is logged');
        System.assert(warnings[0].startsWith(KEY_NEW), 'Warning names the respondent key');
        System.assertEquals(navUnitId('1234'), memberByKey(KEY_NEW).NAV_Unit__c, 'NAV unit from the account');
    }

    @IsTest
    static void skipsWhenNeitherAddressNorAccountGivesNavUnit() {
        String csv = MUNICIPALITY_HEADER + KEY_NO_NAV_UNIT + ';' + ORG_NO_NAV_UNIT + ';9999;9999\n';

        Test.startTest();
        TAG_SurveyXactMemberImportService.ImportResult result = TAG_SurveyXactMemberImportService.importFromCsv(
            csv,
            campaignYear,
            false,
            new List<String>()
        );
        Test.stopTest();

        System.assertEquals(0, result.membersCreated, 'No member created');
        System.assertEquals(1, result.skippedNoNavUnit, 'Counted as missing NAV unit');
    }
}
