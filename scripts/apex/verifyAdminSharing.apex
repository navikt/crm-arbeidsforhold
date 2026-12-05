// Verifies ADR-0010 record visibility in a scratch org. Run twice: the first run creates
// API-only minimum-access verification users (they use the free Salesforce Integration licences) and group memberships, later runs report visibility.
// sf apex run --target-org crm-arbeidsforhold --file scripts/apex/verifyAdminSharing.apex
Map<String, String> groupByAlias = new Map<String, String>{
    'aaregrd' => 'AAREG_Admin_Read',
    'aareged' => 'AAREG_Admin_Edit',
    'aaregno' => null
};
Profile minimumAccess = [SELECT Id FROM Profile WHERE Name = 'Minimum Access - API Only Integrations' LIMIT 1];
PermissionSet viewer = [SELECT Id FROM PermissionSet WHERE Name = 'AAREG_Admin_Viewer' LIMIT 1];
String suffix = '@aareg-sharing-verify.' + UserInfo.getOrganizationId() + '.invalid';
Map<String, User> users = new Map<String, User>();
for (User existing : [SELECT Id, Alias FROM User WHERE Username LIKE :('%' + suffix)]) {
    users.put(existing.Alias, existing);
}
List<User> created = new List<User>();
for (String alias : groupByAlias.keySet()) {
    if (!users.containsKey(alias)) {
        User user = new User(
            Alias = alias,
            Username = alias + suffix,
            Email = alias + '@example.invalid',
            LastName = 'Sharing Verify ' + alias,
            ProfileId = minimumAccess.Id,
            TimeZoneSidKey = 'Europe/Paris',
            LocaleSidKey = 'no_NO',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US'
        );
        created.add(user);
        users.put(alias, user);
    }
}
if (!created.isEmpty()) {
    insert created;
    List<SObject> setup = new List<SObject>();
    Map<String, Id> groupIds = new Map<String, Id>();
    for (Group adminGroup : [SELECT Id, DeveloperName FROM Group WHERE DeveloperName IN :groupByAlias.values()]) {
        groupIds.put(adminGroup.DeveloperName, adminGroup.Id);
    }
    for (User user : created) {
        setup.add(new PermissionSetAssignment(AssigneeId = user.Id, PermissionSetId = viewer.Id));
        String groupName = groupByAlias.get(user.Alias);
        if (groupName != null) {
            setup.add(new GroupMember(GroupId = groupIds.get(groupName), UserOrGroupId = user.Id));
        }
    }
    insert setup;
    System.debug('VERIFY created users; run the script again to check visibility');
    return;
}
// UserRecordAccess accepts at most 200 record ids per query, so every record is checked in pages.
Map<String, Integer> totalByObject = new Map<String, Integer>{
    'Application__c' => [SELECT COUNT() FROM Application__c],
    'Agreement__c' => [SELECT COUNT() FROM Agreement__c],
    'Inquiry__c' => [SELECT COUNT() FROM Inquiry__c]
};
for (String objectName : totalByObject.keySet()) {
    Map<String, Integer> readable = new Map<String, Integer>();
    Map<String, Integer> editable = new Map<String, Integer>();
    for (String alias : groupByAlias.keySet()) {
        readable.put(alias, 0);
        editable.put(alias, 0);
    }
    Integer checked = 0;
    Boolean complete = true;
    for (List<SObject> page : Database.query('SELECT Id FROM ' + objectName + ' ORDER BY Id')) {
        Set<Id> ids = new Map<Id, SObject>(page).keySet();
        if (Limits.getQueries() + groupByAlias.size() >= Limits.getLimitQueries()) {
            complete = false;
            break;
        }
        for (String alias : groupByAlias.keySet()) {
            for (UserRecordAccess access : [
                SELECT RecordId, HasReadAccess, HasEditAccess
                FROM UserRecordAccess
                WHERE UserId = :users.get(alias).Id AND RecordId IN :ids
            ]) {
                readable.put(alias, readable.get(alias) + (access.HasReadAccess ? 1 : 0));
                editable.put(alias, editable.get(alias) + (access.HasEditAccess ? 1 : 0));
            }
        }
        checked += ids.size();
    }
    Integer total = totalByObject.get(objectName);
    if (!complete || checked != total) {
        System.debug('VERIFY INCOMPLETE ' + objectName + ' checked=' + checked + ' total=' + total + ' (SOQL limit reached; results below are partial)');
    }
    for (String alias : groupByAlias.keySet()) {
        System.debug('VERIFY ' + groupByAlias.get(alias) + ' ' + objectName + ' total=' + total + ' checked=' + checked + ' read=' + readable.get(alias) + ' edit=' + editable.get(alias));
    }
}
