export function createApplicationPayload(application, basisCodes, relatedContacts) {
    const applicationRecord = { ...application };
    delete applicationRecord.organizationName;

    return {
        application: applicationRecord,
        basisCode: basisCodes.map((record) => {
            const basisCode = { ...record };
            delete basisCode.uuid;
            return basisCode;
        }),
        relatedContacts: relatedContacts
            .filter((record) => record.Name)
            .map((record) => {
                const relatedContact = { ...record };
                delete relatedContact.uuid;
                return relatedContact;
            })
    };
}
