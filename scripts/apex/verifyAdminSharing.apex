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
Map<String, List<Id>> recordsByObject = new Map<String, List<Id>>{
    'Application__c' => new List<Id>(new Map<Id, Application__c>([SELECT Id FROM Application__c LIMIT 200]).keySet()),
    'Agreement__c' => new List<Id>(new Map<Id, Agreement__c>([SELECT Id FROM Agreement__c LIMIT 200]).keySet()),
    'Inquiry__c' => new List<Id>(new Map<Id, Inquiry__c>([SELECT Id FROM Inquiry__c LIMIT 200]).keySet())
};
for (String alias : groupByAlias.keySet()) {
    for (String objectName : recordsByObject.keySet()) {
        List<Id> ids = recordsByObject.get(objectName);
        Integer readable = 0;
        Integer editable = 0;
        for (UserRecordAccess access : [
            SELECT RecordId, HasReadAccess, HasEditAccess
            FROM UserRecordAccess
            WHERE UserId = :users.get(alias).Id AND RecordId IN :ids
        ]) {
            readable += access.HasReadAccess ? 1 : 0;
            editable += access.HasEditAccess ? 1 : 0;
        }
        System.debug('VERIFY ' + groupByAlias.get(alias) + ' ' + objectName + ' total=' + ids.size() + ' read=' + readable + ' edit=' + editable);
    }
}
