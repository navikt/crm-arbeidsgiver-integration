@IsTest
private class TAG_SurveyXactMemberImportParserTest {
    @IsTest
    static void parsesKeyAndOrganizationNumber() {
        String csv =
            'survey;respnokk;bedrnr;offnavn\n' +
            '123456;ABCDEFGH1234;999000101;Acme\n' +
            '123456;ABCDEFGH2345;999000102;Beta\n';

        List<TAG_SurveyXactMemberImportParser.Respondent> rows = TAG_SurveyXactMemberImportParser.parse(csv);

        System.assertEquals(2, rows.size(), 'Two data rows expected');
        System.assertEquals('ABCDEFGH1234', rows[0].externalKey, 'First key');
        System.assertEquals('999000101', rows[0].organizationNumber, 'First organisation number');
        System.assertEquals('ABCDEFGH2345', rows[1].externalKey, 'Second key');
        System.assertEquals('999000102', rows[1].organizationNumber, 'Second organisation number');
    }

    @IsTest
    static void findsColumnsByNameNotPosition() {
        String csv = 'bedrnr;offnavn;respnokk\n' + '999000101;Acme;ABCDEFGH1234\n';

        List<TAG_SurveyXactMemberImportParser.Respondent> rows = TAG_SurveyXactMemberImportParser.parse(csv);

        System.assertEquals('ABCDEFGH1234', rows[0].externalKey, 'Key found regardless of position');
        System.assertEquals(
            '999000101',
            rows[0].organizationNumber,
            'Organisation number found regardless of position'
        );
    }

    @IsTest
    static void handlesQuotedDelimiterNewlineAndEscapedQuotes() {
        String csv =
            'respnokk;offnavn;bedrnr\n' +
            'ABCDEFGH1234;"Acme; Inc";999000101\n' +
            'ABCDEFGH2345;"Line1\nLine2";999000102\n' +
            'ABCDEFGH3456;"He said ""hi""";999000103\n';

        List<TAG_SurveyXactMemberImportParser.Respondent> rows = TAG_SurveyXactMemberImportParser.parse(csv);

        System.assertEquals(3, rows.size(), 'Three data rows expected');
        System.assertEquals('999000101', rows[0].organizationNumber, 'Embedded delimiter does not shift columns');
        System.assertEquals('999000102', rows[1].organizationNumber, 'Embedded newline does not shift columns');
        System.assertEquals('ABCDEFGH3456', rows[2].externalKey, 'Key after quoted rows');
    }

    @IsTest
    static void missingColumnsYieldNullValues() {
        String csv = 'survey;offnavn\n' + '123456;Acme\n';

        List<TAG_SurveyXactMemberImportParser.Respondent> rows = TAG_SurveyXactMemberImportParser.parse(csv);

        System.assertEquals(1, rows.size(), 'Row still parsed');
        System.assertEquals(null, rows[0].externalKey, 'Key is null when column is absent');
        System.assertEquals(null, rows[0].organizationNumber, 'Organisation number is null when column is absent');
    }

    @IsTest
    static void parsesPostalAddressMunicipalityAndPostalCode() {
        String csv =
            'respnokk;bedrnr;kommu_f;postnr_f;kommu_2;postnr_2\n' +
            'ABCDEFGH1234;999000101;5607;"9811";5601;"9513"\n' +
            'ABCDEFGH2345;999000102;301;"0150";301;"0150"\n' +
            'ABCDEFGH3456;999000103;;"";;""\n';

        List<TAG_SurveyXactMemberImportParser.Respondent> rows = TAG_SurveyXactMemberImportParser.parse(csv);

        System.assertEquals('5607', rows[0].municipalityNumber, 'Municipality from kommu_f, not kommu_2');
        System.assertEquals('9811', rows[0].postalCode, 'Postal code from postnr_f, not postnr_2');
        System.assertEquals('0301', rows[1].municipalityNumber, 'Leading zero restored');
        System.assertEquals('0150', rows[1].postalCode, 'Quoted postal code kept as is');
        System.assertEquals(null, rows[2].municipalityNumber, 'Blank municipality is null');
        System.assertEquals(null, rows[2].postalCode, 'Blank postal code is null');
    }

    @IsTest
    static void skipsTrailingEmptyRow() {
        String csv = 'respnokk;bedrnr\n' + 'ABCDEFGH1234;999000101\n' + '\n';

        List<TAG_SurveyXactMemberImportParser.Respondent> rows = TAG_SurveyXactMemberImportParser.parse(csv);

        System.assertEquals(1, rows.size(), 'Trailing empty line is ignored');
    }

    @IsTest
    static void handlesBlankInput() {
        System.assertEquals(0, TAG_SurveyXactMemberImportParser.parse(null).size(), 'Null yields empty');
        System.assertEquals(0, TAG_SurveyXactMemberImportParser.parse('').size(), 'Empty yields empty');
    }
}
