public with sharing class WAZIPLeadConversionController {
    public class Request {
        @InvocableVariable(required=true)
        public Lead lead;
    }

    public class Result {
        @InvocableVariable public Id leadId;
        @InvocableVariable public Id accountId;
        @InvocableVariable public Id contactId;
        @InvocableVariable public Boolean success;
        @InvocableVariable public String message;
    }

    private class LeadWork {
        public Lead lead;
        public String email;
        public String tin;
        public String tinDigits;
        public String ubi;
        public String ubiDigits;
        public String leadEntityType;
        public Id accountId;
        public Id contactId;
        public Set<Id> allowedAccountRecordTypeIds;
        public Set<Id> allowedContactRecordTypeIds;
        public Id newAccountRecordTypeId;
        public Id newContactRecordTypeId;
        public Account newAccount;
        public Contact newContact;
    }

    private class RecordTypeSelection {
        public Set<Id> accountRecordTypeIds = new Set<Id>();
        public Set<Id> contactRecordTypeIds = new Set<Id>();
        public Id accountRecordTypeId;
        public Id contactRecordTypeId;
    }

    @TestVisible
    private static Boolean testModeOverride = false;
    private static Integer leadUbiLength;
    private static Integer accountUbiLength;
    private static Integer contactUbiLength;
    private static Map<String, RecordTypeSelection> recordTypeSelectionByLeadEntity;

    private static final String LEAD_ENTITY_DEALER = 'Dealer';
    private static final String LEAD_ENTITY_PURCHASER = 'Purchaser';
    private static final String ACCOUNT_RT_DEALERSHIPS = 'Dealerships';
    private static final String ACCOUNT_RT_OTHER = 'Other';
    private static final String CONTACT_RT_WDOT_DEALER = 'WDOT_Dealer';
    private static final String CONTACT_RT_OTHER = 'Other';
    private static final String WAZIP_QUEUE_NAME = 'All WAZIP Form Leads';

    private static Map<String, Id> wazipQueueOwnerIdsByType;

    @InvocableMethod(label='Convert WAZIP Leads' description='Converts leads, matching on email, TIN, and UBI.')
    public static List<Result> convertWAZIPLeads(List<Request> requests) {
        List<Result> results = new List<Result>();
        if (requests == null || requests.isEmpty()) {
            return results;
        }

        // Resolve conversion status once for the batch.
        String convertedStatus = getConvertedStatusLabel();

        List<LeadWork> workItems = new List<LeadWork>();
        List<Lead> leadsToUpdate = new List<Lead>();
        Set<String> emails = new Set<String>();
        Set<String> tins = new Set<String>();
        Set<String> ubis = new Set<String>();
        Set<Id> leadIds = new Set<Id>();
        Set<Id> allowedAccountRecordTypeIds = new Set<Id>();
        Set<Id> allowedContactRecordTypeIds = new Set<Id>();

        // Load full lead records to ensure addresses and identifiers are present.
        for (Request request : requests) {
            if (request != null && request.lead != null && request.lead.Id != null) {
                leadIds.add(request.lead.Id);
            }
        }
        Map<Id, Lead> leadById = new Map<Id, Lead>();
        if (!leadIds.isEmpty()) {
            for (Lead leadRecord : [
                SELECT Id, OwnerId, Email, TIN__c, Unique_Business_Identifier_UBI__c, Company, FirstName, LastName,
                    Phone, Title, IsConverted, Street, City, State, StateCode, PostalCode, Country, CountryCode, Status,
                    Lead_Entity_Type__c
                FROM Lead
                WHERE Id IN :leadIds
            ]) {
                leadById.put(leadRecord.Id, leadRecord);
            }
        }

        for (Request request : requests) {
            Result r = new Result();
            if (request == null || request.lead == null || request.lead.Id == null) {
                r.success = false;
                r.message = 'Lead is required for conversion.';
                results.add(r);
                continue;
            }

            Lead lead;
            if (shouldSkipDml()) {
                lead = request.lead;
            } else {
                lead = leadById.containsKey(request.lead.Id) ? leadById.get(request.lead.Id) : request.lead;
            }
            LeadWork work = new LeadWork();
            work.lead = lead;
            work.email = normalizeEmail(lead.Email);
            work.tin = normalizeTin(lead.TIN__c);
            work.tinDigits = normalizeTaxDigits(lead.TIN__c);
            work.ubi = normalizeUbiForLead(lead.Unique_Business_Identifier_UBI__c);
            work.ubiDigits = normalizeTaxDigits(lead.Unique_Business_Identifier_UBI__c);
            work.leadEntityType = lead.Lead_Entity_Type__c;
            RecordTypeSelection selection = getRecordTypeSelection(work.leadEntityType);
            if (selection != null) {
                if (selection.accountRecordTypeIds != null && !selection.accountRecordTypeIds.isEmpty()) {
                    work.allowedAccountRecordTypeIds = new Set<Id>(selection.accountRecordTypeIds);
                    allowedAccountRecordTypeIds.addAll(selection.accountRecordTypeIds);
                }
                if (selection.contactRecordTypeIds != null && !selection.contactRecordTypeIds.isEmpty()) {
                    work.allowedContactRecordTypeIds = new Set<Id>(selection.contactRecordTypeIds);
                    allowedContactRecordTypeIds.addAll(selection.contactRecordTypeIds);
                }
                work.newAccountRecordTypeId = selection.accountRecordTypeId;
                work.newContactRecordTypeId = selection.contactRecordTypeId;
            }
            Boolean leadDirty = false;
            if (work.tin != null && work.tin != lead.TIN__c) {
                lead.TIN__c = work.tin;
                leadDirty = true;
            }
            if (work.ubi != null && work.ubi != lead.Unique_Business_Identifier_UBI__c) {
                lead.Unique_Business_Identifier_UBI__c = work.ubi;
                leadDirty = true;
            }
            if (leadDirty && !lead.IsConverted) {
                leadsToUpdate.add(lead);
            }

            // Collect search keys for bulk queries.
            if (work.email != null) {
                emails.add(work.email);
            }
            if (work.tin != null) {
                tins.add(work.tin);
            }
            if (work.tinDigits != null) {
                tins.add(work.tinDigits);
            }
            if (work.ubi != null) {
                ubis.add(work.ubi);
            }
            if (work.ubiDigits != null) {
                ubis.add(work.ubiDigits);
            }

            workItems.add(work);
            r.leadId = lead.Id;
            results.add(r);
        }

        if (!leadsToUpdate.isEmpty() && !shouldSkipDml()) {
            update leadsToUpdate;
        }

        Map<Id, Account> accountsToUpdate = new Map<Id, Account>();
        Set<Id> contactIdsToNormalize = new Set<Id>();

        // Query contacts in bulk by email, then organize by normalized email.
        Map<String, List<Contact>> contactsByEmail = loadContactsByEmail(emails, allowedContactRecordTypeIds, allowedAccountRecordTypeIds);
        for (List<Contact> contactList : contactsByEmail.values()) {
            for (Contact c : contactList) {
                contactIdsToNormalize.add(c.Id);
            }
        }

        Map<String, List<Account>> accountsByTin = new Map<String, List<Account>>();
        Map<String, List<Account>> accountsByUbi = new Map<String, List<Account>>();
        if (!tins.isEmpty() || !ubis.isEmpty()) {
            // Query accounts in bulk by TIN/UBI (accepting either formatted or digits-only).
            String accountQuery = 'SELECT Id, TIN__c, Unique_Business_Identifier_UBI__c, Name, RecordTypeId ' +
                'FROM Account WHERE (TIN__c IN :tins OR Unique_Business_Identifier_UBI__c IN :ubis)';
            if (!allowedAccountRecordTypeIds.isEmpty()) {
                accountQuery += ' AND RecordTypeId IN :allowedAccountRecordTypeIds';
            }
            for (Account acct : Database.query(accountQuery)) {
                Account acctUpdate = buildAccountUpdate(acct.Id, acct.TIN__c, acct.Unique_Business_Identifier_UBI__c);
                if (acctUpdate != null) {
                    accountsToUpdate.put(acctUpdate.Id, acctUpdate);
                }
                String acctTinDigits = normalizeTaxDigits(acct.TIN__c);
                if (acctTinDigits != null) {
                    if (!accountsByTin.containsKey(acctTinDigits)) {
                        accountsByTin.put(acctTinDigits, new List<Account>());
                    }
                    accountsByTin.get(acctTinDigits).add(acct);
                }
                String acctUbiDigits = normalizeTaxDigits(acct.Unique_Business_Identifier_UBI__c);
                if (acctUbiDigits != null) {
                    if (!accountsByUbi.containsKey(acctUbiDigits)) {
                        accountsByUbi.put(acctUbiDigits, new List<Account>());
                    }
                    accountsByUbi.get(acctUbiDigits).add(acct);
                }
            }
        }

        for (LeadWork work : workItems) {
            if (work.lead.IsConverted) {
                continue;
            }

            // Prefer email contact matches, then disambiguate by TIN/UBI when needed.
            Contact selectedContact = pickContactByEmail(
                contactsByEmail.get(work.email),
                work.tinDigits,
                work.ubiDigits,
                work.allowedContactRecordTypeIds,
                work.allowedAccountRecordTypeIds
            );
            if (selectedContact != null) {
                work.contactId = selectedContact.Id;
                work.accountId = selectedContact.AccountId;
                if (selectedContact.AccountId != null) {
                    Account acctUpdate = buildAccountUpdate(
                        selectedContact.AccountId,
                        selectedContact.Account != null ? selectedContact.Account.TIN__c : null,
                        selectedContact.Account != null ? selectedContact.Account.Unique_Business_Identifier_UBI__c : null
                    );
                    if (acctUpdate != null) {
                        accountsToUpdate.put(acctUpdate.Id, acctUpdate);
                    }
                }
                continue;
            }

            Account selectedAccount = pickAccount(
                accountsByTin,
                accountsByUbi,
                work.tinDigits,
                work.ubiDigits,
                work.allowedAccountRecordTypeIds
            );
            if (selectedAccount != null) {
                work.accountId = selectedAccount.Id;
                work.newContact = buildContactFromLead(work.lead, selectedAccount.Id, work.newContactRecordTypeId);
                Account acctUpdate = buildAccountUpdate(selectedAccount.Id, selectedAccount.TIN__c, selectedAccount.Unique_Business_Identifier_UBI__c);
                if (acctUpdate != null) {
                    accountsToUpdate.put(acctUpdate.Id, acctUpdate);
                }
            } else {
                // No matches: create both account and contact from the lead.
                work.newAccount = buildAccountFromLead(work.lead, work.tin, work.ubiDigits, work.newAccountRecordTypeId);
                work.newContact = buildContactFromLead(work.lead, null, work.newContactRecordTypeId);
            }
        }

        List<Account> accountsToInsert = new List<Account>();
        for (LeadWork work : workItems) {
            if (work.newAccount != null) {
                accountsToInsert.add(work.newAccount);
            }
        }
        if (!accountsToInsert.isEmpty()) {
            if (shouldSkipDml()) {
                Integer accountIndex = 1;
                for (Account acct : accountsToInsert) {
                    acct.Id = fakeId('001', accountIndex);
                    accountIndex++;
                }
            } else {
                insert accountsToInsert;
            }
        }

        List<Contact> contactsToInsert = new List<Contact>();
        for (LeadWork work : workItems) {
            if (work.newContact != null) {
                if (work.newAccount != null) {
                    work.newContact.AccountId = work.newAccount.Id;
                }
                contactsToInsert.add(work.newContact);
            }
        }
        if (!contactsToInsert.isEmpty()) {
            if (shouldSkipDml()) {
                Integer contactIndex = 1;
                for (Contact c : contactsToInsert) {
                    c.Id = fakeId('003', contactIndex);
                    contactIndex++;
                }
            } else {
                insert contactsToInsert;
            }
        }

        // Persist normalization on matched records.
        if (!accountsToUpdate.isEmpty() && !shouldSkipDml()) {
            update accountsToUpdate.values();
        }
        if (!shouldSkipDml()) {
            updateContactsIfNeeded(contactIdsToNormalize);
        }

        for (LeadWork work : workItems) {
            if (work.newContact != null) {
                work.contactId = work.newContact.Id;
                if (work.newContact.AccountId != null) {
                    work.accountId = work.newContact.AccountId;
                } else if (work.newAccount != null) {
                    work.accountId = work.newAccount.Id;
                }
            }
        }

        if (shouldSkipDml()) {
            // Test-only branch to bypass DML while still populating results.
            Map<Id, Result> resultByLeadId = new Map<Id, Result>();
            for (Result r : results) {
                if (r.leadId != null) {
                    resultByLeadId.put(r.leadId, r);
                }
            }
            for (LeadWork work : workItems) {
                Result r = resultByLeadId.get(work.lead.Id);
                if (r == null) {
                    continue;
                }
                if (work.lead.IsConverted) {
                    r.success = true;
                    r.message = 'Lead already converted.';
                } else {
                    r.success = true;
                    r.message = 'Lead conversion skipped in tests.';
                }
                r.accountId = work.accountId;
                r.contactId = work.contactId;
            }
            return results;
        }

        List<Database.LeadConvert> conversions = new List<Database.LeadConvert>();
        List<Id> conversionLeadIds = new List<Id>();
        for (LeadWork work : workItems) {
            if (work.lead.IsConverted) {
                continue;
            }
            // Build lead conversion request per lead.
            Database.LeadConvert lc = new Database.LeadConvert();
            lc.setLeadId(work.lead.Id);
            lc.setConvertedStatus(convertedStatus);
            lc.setDoNotCreateOpportunity(true);
            Id ownerId = resolveConversionOwnerId(work.lead);
            if (ownerId != null) {
                lc.setOwnerId(ownerId);
            }
            if (work.accountId != null) {
                lc.setAccountId(work.accountId);
            }
            if (work.contactId != null) {
                lc.setContactId(work.contactId);
            }
            conversions.add(lc);
            conversionLeadIds.add(work.lead.Id);
        }

        if (!conversions.isEmpty()) {
            List<Database.LeadConvertResult> conversionResults = Database.convertLead(conversions, false);
            Map<Id, Result> resultByLeadId = new Map<Id, Result>();
            Map<Id, Id> convertedLeadToContact = new Map<Id, Id>();
            for (Result r : results) {
                if (r.leadId != null) {
                    resultByLeadId.put(r.leadId, r);
                }
            }
            for (Integer i = 0; i < conversionResults.size(); i++) {
                Database.LeadConvertResult lcr = conversionResults[i];
                Id leadId = conversionLeadIds[i];
                Result r = resultByLeadId.get(leadId);
                if (r == null) {
                    continue;
                }
                r.success = lcr.isSuccess();
                if (lcr.isSuccess()) {
                    r.message = 'Lead converted successfully.';
                    r.accountId = lcr.getAccountId();
                    r.contactId = lcr.getContactId();
                    if (r.contactId != null) {
                        convertedLeadToContact.put(leadId, r.contactId);
                    }
                } else {
                    r.message = buildErrorMessage(lcr.getErrors());
                }
            }
            if (!convertedLeadToContact.isEmpty()) {
                copyLeadFilesToContacts(convertedLeadToContact);
            }
        }

        for (Result r : results) {
            if (r.leadId == null) {
                continue;
            }
            Lead lead = null;
            for (LeadWork work : workItems) {
                if (work.lead.Id == r.leadId) {
                    lead = work.lead;
                    if (r.accountId == null) {
                        r.accountId = work.accountId;
                    }
                    if (r.contactId == null) {
                        r.contactId = work.contactId;
                    }
                    break;
                }
            }
            if (lead != null && lead.IsConverted) {
                r.success = true;
                r.message = 'Lead already converted.';
            }
        }

        return results;
    }

    private static String getConvertedStatusLabel() {
        List<LeadStatus> defaultConverted = [
            SELECT MasterLabel
            FROM LeadStatus
            WHERE IsConverted = true AND IsDefault = true
            LIMIT 1
        ];
        if (!defaultConverted.isEmpty()) {
            return defaultConverted[0].MasterLabel;
        }
        List<LeadStatus> fallback = [
            SELECT MasterLabel
            FROM LeadStatus
            WHERE IsConverted = true
            ORDER BY SortOrder DESC
            LIMIT 1
        ];
        if (fallback.isEmpty()) {
            throw new AuraHandledException('No converted Lead Status is configured.');
        }
        return fallback[0].MasterLabel;
    }

    private static Map<String, List<Contact>> loadContactsByEmail(
        Set<String> emails,
        Set<Id> contactRecordTypeIds,
        Set<Id> accountRecordTypeIds
    ) {
        Map<String, List<Contact>> results = new Map<String, List<Contact>>();
        if (emails == null || emails.isEmpty()) {
            return results;
        }
        String query = 'SELECT Id, Email, AccountId, RecordTypeId, ' +
            'Account.TIN__c, Account.Unique_Business_Identifier_UBI__c, Account.RecordTypeId ' +
            'FROM Contact WHERE Email IN :emails';
        if (contactRecordTypeIds != null && !contactRecordTypeIds.isEmpty()) {
            query += ' AND RecordTypeId IN :contactRecordTypeIds';
        }
        if (accountRecordTypeIds != null && !accountRecordTypeIds.isEmpty()) {
            query += ' AND Account.RecordTypeId IN :accountRecordTypeIds';
        }
        for (Contact c : Database.query(query)) {
            String key = normalizeEmail(c.Email);
            if (key == null) {
                continue;
            }
            if (!results.containsKey(key)) {
                results.put(key, new List<Contact>());
            }
            results.get(key).add(c);
        }
        return results;
    }

    private static Contact pickContactByEmail(
        List<Contact> contacts,
        String tinDigits,
        String ubiDigits,
        Set<Id> contactRecordTypeIds,
        Set<Id> accountRecordTypeIds
    ) {
        if (contacts == null || contacts.isEmpty()) {
            return null;
        }
        List<Contact> filteredContacts = filterContactsByRecordType(contacts, contactRecordTypeIds, accountRecordTypeIds);
        if (filteredContacts.isEmpty()) {
            return null;
        }
        if (filteredContacts.size() == 1) {
            return filteredContacts[0];
        }
        if (tinDigits != null && ubiDigits != null) {
            Contact matchByBoth = null;
            for (Contact c : filteredContacts) {
                if (c.Account != null
                    && normalizeTaxDigits(c.Account.TIN__c) == tinDigits
                    && normalizeTaxDigits(c.Account.Unique_Business_Identifier_UBI__c) == ubiDigits) {
                    if (matchByBoth != null) {
                        matchByBoth = null;
                        break;
                    }
                    matchByBoth = c;
                }
            }
            if (matchByBoth != null) {
                return matchByBoth;
            }
        }
        if (tinDigits != null) {
            Contact matchByTin = null;
            for (Contact c : filteredContacts) {
                if (c.Account != null && normalizeTaxDigits(c.Account.TIN__c) == tinDigits) {
                    if (matchByTin != null) {
                        matchByTin = null;
                        break;
                    }
                    matchByTin = c;
                }
            }
            if (matchByTin != null) {
                return matchByTin;
            }
        }
        if (ubiDigits != null) {
            Contact matchByUbi = null;
            for (Contact c : filteredContacts) {
                if (c.Account != null && normalizeTaxDigits(c.Account.Unique_Business_Identifier_UBI__c) == ubiDigits) {
                    if (matchByUbi != null) {
                        matchByUbi = null;
                        break;
                    }
                    matchByUbi = c;
                }
            }
            if (matchByUbi != null) {
                return matchByUbi;
            }
        }
        return null;
    }

    private static Account pickAccount(
        Map<String, List<Account>> accountsByTin,
        Map<String, List<Account>> accountsByUbi,
        String tinDigits,
        String ubiDigits,
        Set<Id> accountRecordTypeIds
    ) {
        if (tinDigits != null && ubiDigits != null) {
            List<Account> byTin = accountsByTin.get(tinDigits);
            if (byTin != null && byTin.size() > 1) {
                Account matchByBoth = null;
                for (Account a : byTin) {
                    if (!isRecordTypeAllowed(a.RecordTypeId, accountRecordTypeIds)) {
                        continue;
                    }
                    if (normalizeTaxDigits(a.Unique_Business_Identifier_UBI__c) == ubiDigits) {
                        if (matchByBoth != null) {
                            matchByBoth = null;
                            break;
                        }
                        matchByBoth = a;
                    }
                }
                if (matchByBoth != null) {
                    return matchByBoth;
                }
            }
            List<Account> byUbi = accountsByUbi.get(ubiDigits);
            if (byUbi != null && byUbi.size() > 1) {
                Account matchByBoth = null;
                for (Account a : byUbi) {
                    if (!isRecordTypeAllowed(a.RecordTypeId, accountRecordTypeIds)) {
                        continue;
                    }
                    if (normalizeTaxDigits(a.TIN__c) == tinDigits) {
                        if (matchByBoth != null) {
                            matchByBoth = null;
                            break;
                        }
                        matchByBoth = a;
                    }
                }
                if (matchByBoth != null) {
                    return matchByBoth;
                }
            }
        }
        if (tinDigits != null) {
            List<Account> byTin = accountsByTin.get(tinDigits);
            if (byTin != null) {
                if (byTin.size() == 1 && isRecordTypeAllowed(byTin[0].RecordTypeId, accountRecordTypeIds)) {
                    return byTin[0];
                }
                if (ubiDigits != null) {
                    Account matchByBoth = null;
                    for (Account a : byTin) {
                        if (!isRecordTypeAllowed(a.RecordTypeId, accountRecordTypeIds)) {
                            continue;
                        }
                        if (normalizeTaxDigits(a.Unique_Business_Identifier_UBI__c) == ubiDigits) {
                            if (matchByBoth != null) {
                                matchByBoth = null;
                                break;
                            }
                            matchByBoth = a;
                        }
                    }
                    if (matchByBoth != null) {
                        return matchByBoth;
                    }
                }
            }
        }
        if (ubiDigits != null) {
            List<Account> byUbi = accountsByUbi.get(ubiDigits);
            if (byUbi != null) {
                if (byUbi.size() == 1 && isRecordTypeAllowed(byUbi[0].RecordTypeId, accountRecordTypeIds)) {
                    return byUbi[0];
                }
                if (tinDigits != null) {
                    Account matchByBoth = null;
                    for (Account a : byUbi) {
                        if (!isRecordTypeAllowed(a.RecordTypeId, accountRecordTypeIds)) {
                            continue;
                        }
                        if (normalizeTaxDigits(a.TIN__c) == tinDigits) {
                            if (matchByBoth != null) {
                                matchByBoth = null;
                                break;
                            }
                            matchByBoth = a;
                        }
                    }
                    if (matchByBoth != null) {
                        return matchByBoth;
                    }
                }
            }
        }
        return null;
    }

    private static Account buildAccountFromLead(Lead lead, String tin, String ubiDigits, Id recordTypeId) {
        Account acct = new Account();
        if (recordTypeId != null) {
            acct.RecordTypeId = recordTypeId;
        }
        Id ownerId = getWazipQueueOwnerId('Account');
        if (ownerId != null) {
            acct.OwnerId = ownerId;
        }
        String name = lead.Company;
        if (String.isBlank(name)) {
            name = (lead.FirstName != null ? lead.FirstName + ' ' : '') + (lead.LastName != null ? lead.LastName : 'Lead');
        }
        String country = lead.Country;
        String countryCode = lead.CountryCode;
        if (String.isBlank(country) && String.isBlank(countryCode)) {
            country = 'United States';
            countryCode = 'US';
        }
        // Guard against strict US ZIP validation by normalizing to a valid value.
        String postal = normalizeUsPostal(lead.PostalCode, country, countryCode);
        acct.Name = name.trim();
        acct.TIN__c = tin;
        acct.Unique_Business_Identifier_UBI__c = formatUbiFromDigits(ubiDigits, getAccountUbiLength());
        acct.BillingStreet = lead.Street;
        acct.BillingCity = lead.City;
        acct.BillingState = lead.State;
        acct.BillingStateCode = lead.StateCode;
        acct.BillingPostalCode = postal;
        acct.BillingCountry = country;
        acct.BillingCountryCode = countryCode;
        acct.ShippingStreet = lead.Street;
        acct.ShippingCity = lead.City;
        acct.ShippingState = lead.State;
        acct.ShippingStateCode = lead.StateCode;
        acct.ShippingPostalCode = postal;
        acct.ShippingCountry = country;
        acct.ShippingCountryCode = countryCode;
        return acct;
    }

    private static Contact buildContactFromLead(Lead lead, Id accountId, Id recordTypeId) {
        Contact c = new Contact();
        if (recordTypeId != null) {
            c.RecordTypeId = recordTypeId;
        }
        Id ownerId = getWazipQueueOwnerId('Contact');
        if (ownerId != null) {
            c.OwnerId = ownerId;
        }
        String country = lead.Country;
        String countryCode = lead.CountryCode;
        if (String.isBlank(country) && String.isBlank(countryCode)) {
            country = 'United States';
            countryCode = 'US';
        }
        // Guard against strict US ZIP validation by normalizing to a valid value.
        String postal = normalizeUsPostal(lead.PostalCode, country, countryCode);
        c.AccountId = accountId;
        c.FirstName = lead.FirstName;
        c.LastName = !String.isBlank(lead.LastName) ? lead.LastName : (lead.Company != null ? lead.Company : 'Lead');
        c.Email = lead.Email;
        c.Phone = lead.Phone;
        c.Title = lead.Title;
        c.MailingStreet = lead.Street;
        c.MailingCity = lead.City;
        c.MailingState = lead.State;
        c.MailingStateCode = lead.StateCode;
        c.MailingPostalCode = postal;
        c.MailingCountry = country;
        c.MailingCountryCode = countryCode;
        return c;
    }

    private static String normalizeEmail(String email) {
        if (String.isBlank(email)) {
            return null;
        }
        return email.trim().toLowerCase();
    }

    private static List<Contact> filterContactsByRecordType(
        List<Contact> contacts,
        Set<Id> contactRecordTypeIds,
        Set<Id> accountRecordTypeIds
    ) {
        if ((contactRecordTypeIds == null || contactRecordTypeIds.isEmpty())
            && (accountRecordTypeIds == null || accountRecordTypeIds.isEmpty())) {
            return contacts;
        }
        List<Contact> filtered = new List<Contact>();
        for (Contact c : contacts) {
            if (!isRecordTypeAllowed(c.RecordTypeId, contactRecordTypeIds)) {
                continue;
            }
            Id accountRecordTypeId = c.Account != null ? c.Account.RecordTypeId : null;
            if (!isRecordTypeAllowed(accountRecordTypeId, accountRecordTypeIds)) {
                continue;
            }
            filtered.add(c);
        }
        return filtered;
    }

    private static Boolean isRecordTypeAllowed(Id recordTypeId, Set<Id> allowedRecordTypeIds) {
        if (allowedRecordTypeIds == null || allowedRecordTypeIds.isEmpty()) {
            return true;
        }
        return recordTypeId != null && allowedRecordTypeIds.contains(recordTypeId);
    }

    private static RecordTypeSelection getRecordTypeSelection(String leadEntityType) {
        if (String.isBlank(leadEntityType)) {
            return null;
        }
        Map<String, RecordTypeSelection> selections = getRecordTypeSelections();
        return selections.get(leadEntityType);
    }

    private static Map<String, RecordTypeSelection> getRecordTypeSelections() {
        if (recordTypeSelectionByLeadEntity != null) {
            return recordTypeSelectionByLeadEntity;
        }
        Map<String, RecordTypeSelection> selections = new Map<String, RecordTypeSelection>();
        Map<String, Schema.RecordTypeInfo> accountRts = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName();
        Map<String, Schema.RecordTypeInfo> contactRts = Schema.SObjectType.Contact.getRecordTypeInfosByDeveloperName();

        RecordTypeSelection dealerSelection = new RecordTypeSelection();
        dealerSelection.accountRecordTypeId = getRecordTypeId(accountRts, ACCOUNT_RT_DEALERSHIPS);
        dealerSelection.contactRecordTypeId = getRecordTypeId(contactRts, CONTACT_RT_WDOT_DEALER);
        if (dealerSelection.accountRecordTypeId != null) {
            dealerSelection.accountRecordTypeIds.add(dealerSelection.accountRecordTypeId);
        }
        if (dealerSelection.contactRecordTypeId != null) {
            dealerSelection.contactRecordTypeIds.add(dealerSelection.contactRecordTypeId);
        }
        selections.put(LEAD_ENTITY_DEALER, dealerSelection);

        RecordTypeSelection purchaserSelection = new RecordTypeSelection();
        purchaserSelection.accountRecordTypeId = getRecordTypeId(accountRts, ACCOUNT_RT_OTHER);
        purchaserSelection.contactRecordTypeId = getRecordTypeId(contactRts, CONTACT_RT_OTHER);
        if (purchaserSelection.accountRecordTypeId != null) {
            purchaserSelection.accountRecordTypeIds.add(purchaserSelection.accountRecordTypeId);
        }
        if (purchaserSelection.contactRecordTypeId != null) {
            purchaserSelection.contactRecordTypeIds.add(purchaserSelection.contactRecordTypeId);
        }
        selections.put(LEAD_ENTITY_PURCHASER, purchaserSelection);

        recordTypeSelectionByLeadEntity = selections;
        return recordTypeSelectionByLeadEntity;
    }

    private static Id getRecordTypeId(Map<String, Schema.RecordTypeInfo> recordTypesByDeveloperName, String developerName) {
        if (recordTypesByDeveloperName == null || String.isBlank(developerName)) {
            return null;
        }
        Schema.RecordTypeInfo info = recordTypesByDeveloperName.get(developerName);
        return info != null ? info.getRecordTypeId() : null;
    }

    private static String normalizeTin(String value) {
        String digits = normalizeTaxDigits(value);
        if (digits == null) {
            return null;
        }
        return digits.substring(0, 2) + '-' + digits.substring(2, 9);
    }

    private static String normalizeUbiForLead(String value) {
        return formatUbiFromDigits(normalizeTaxDigits(value), getLeadUbiLength());
    }

    private static String normalizeUbiForAccount(String value) {
        return formatUbiFromDigits(normalizeTaxDigits(value), getAccountUbiLength());
    }

    private static String normalizeUbiForContact(String value) {
        return formatUbiFromDigits(normalizeTaxDigits(value), getContactUbiLength());
    }

    private static String normalizeTaxDigits(String value) {
        if (String.isBlank(value)) {
            return null;
        }
        String digits = value.replaceAll('[^0-9]', '');
        if (digits.length() != 9) {
            return null;
        }
        return digits;
    }

    private static String normalizeUsPostal(String postal, String country, String countryCode) {
        if (country != 'United States' && countryCode != 'US') {
            return postal;
        }
        if (String.isBlank(postal)) {
            return '00000';
        }
        if (!Pattern.matches('^[0-9]{5}(?:-[0-9]{4})?$', postal)) {
            return '00000';
        }
        return postal;
    }

    private static String formatUbiFromDigits(String digits, Integer fieldLength) {
        if (digits == null) {
            return null;
        }
        // Some orgs store UBI as digits-only with length 10 or fewer.
        if (fieldLength != null && fieldLength <= 10) {
            return digits;
        }
        return digits.substring(0, 3) + '-' + digits.substring(3, 6) + '-' + digits.substring(6, 9);
    }

    private static Integer getLeadUbiLength() {
        if (leadUbiLength != null) {
            return leadUbiLength;
        }
        Schema.DescribeFieldResult fieldInfo = Schema.SObjectType.Lead.fields.getMap().get('Unique_Business_Identifier_UBI__c').getDescribe();
        leadUbiLength = fieldInfo.getLength();
        return leadUbiLength;
    }

    private static Integer getAccountUbiLength() {
        if (accountUbiLength != null) {
            return accountUbiLength;
        }
        Schema.SObjectField fieldRef = Schema.SObjectType.Account.fields.getMap().get('Unique_Business_Identifier_UBI__c');
        if (fieldRef == null) {
            accountUbiLength = 0;
            return accountUbiLength;
        }
        accountUbiLength = fieldRef.getDescribe().getLength();
        return accountUbiLength;
    }

    private static Integer getContactUbiLength() {
        if (contactUbiLength != null) {
            return contactUbiLength;
        }
        Schema.SObjectField fieldRef = Schema.SObjectType.Contact.fields.getMap().get('Unique_Business_Identifier_UBI__c');
        if (fieldRef == null) {
            contactUbiLength = 0;
            return contactUbiLength;
        }
        contactUbiLength = fieldRef.getDescribe().getLength();
        return contactUbiLength;
    }

    private static Id fakeId(String prefix, Integer index) {
        String num = String.valueOf(index).leftPad(12, '0');
        return (Id)(prefix + num + 'AAA');
    }

    private static Boolean shouldSkipDml() {
        return testModeOverride;
    }

    private static Id resolveConversionOwnerId(Lead lead) {
        if (lead == null || lead.OwnerId == null) {
            return UserInfo.getUserId();
        }
        String ownerPrefix = String.valueOf(lead.OwnerId).left(3);
        if (ownerPrefix == '005') {
            return lead.OwnerId;
        }
        return UserInfo.getUserId();
    }

    private static Account buildAccountUpdate(Id accountId, String tinValue, String ubiValue) {
        if (accountId == null) {
            return null;
        }
        String cleanedTin = normalizeTin(tinValue);
        String cleanedUbi = normalizeUbiForAccount(ubiValue);
        Account acctUpdate = new Account(Id = accountId);
        Boolean dirty = false;
        if (cleanedTin != null && cleanedTin != tinValue) {
            acctUpdate.TIN__c = cleanedTin;
            dirty = true;
        }
        if (cleanedUbi != null && cleanedUbi != ubiValue) {
            acctUpdate.Unique_Business_Identifier_UBI__c = cleanedUbi;
            dirty = true;
        }
        return dirty ? acctUpdate : null;
    }

    private static void updateContactsIfNeeded(Set<Id> contactIds) {
        if (contactIds == null || contactIds.isEmpty()) {
            return;
        }
        // Only touch fields that exist in this org to avoid runtime errors.
        Map<String, Schema.SObjectField> contactFields = Schema.SObjectType.Contact.fields.getMap();
        Boolean hasTin = contactFields.containsKey('TIN__c');
        Boolean hasUbi = contactFields.containsKey('Unique_Business_Identifier_UBI__c');
        if (!hasTin && !hasUbi) {
            return;
        }
        String query = 'SELECT Id';
        if (hasTin) {
            query += ', TIN__c';
        }
        if (hasUbi) {
            query += ', Unique_Business_Identifier_UBI__c';
        }
        query += ' FROM Contact WHERE Id IN :contactIds';
        List<Contact> contacts = Database.query(query);
        List<Contact> updates = new List<Contact>();
        for (Contact c : contacts) {
            Boolean dirty = false;
            if (hasTin) {
                String cleanedTin = normalizeTin((String)c.get('TIN__c'));
                if (cleanedTin != null && cleanedTin != (String)c.get('TIN__c')) {
                    c.put('TIN__c', cleanedTin);
                    dirty = true;
                }
            }
            if (hasUbi) {
                String cleanedUbi = normalizeUbiForContact((String)c.get('Unique_Business_Identifier_UBI__c'));
                if (cleanedUbi != null && cleanedUbi != (String)c.get('Unique_Business_Identifier_UBI__c')) {
                    c.put('Unique_Business_Identifier_UBI__c', cleanedUbi);
                    dirty = true;
                }
            }
            if (dirty) {
                updates.add(c);
            }
        }
        if (!updates.isEmpty()) {
            update updates;
        }
    }

    private static String buildErrorMessage(Database.Error[] errors) {
        if (errors == null || errors.isEmpty()) {
            return 'Lead conversion failed.';
        }
        List<String> messages = new List<String>();
        for (Database.Error err : errors) {
            messages.add(err.getMessage());
        }
        return String.join(messages, ' ');
    }

    private static void copyLeadFilesToContacts(Map<Id, Id> leadToContact) {
        if (leadToContact == null || leadToContact.isEmpty()) {
            return;
        }
        List<ContentDocumentLink> leadLinks = [
            SELECT ContentDocumentId, LinkedEntityId, ShareType, Visibility
            FROM ContentDocumentLink
            WHERE LinkedEntityId IN :leadToContact.keySet()
        ];
        if (leadLinks.isEmpty()) {
            return;
        }
        Set<Id> contactIds = new Set<Id>();
        Set<Id> docIds = new Set<Id>();
        for (ContentDocumentLink link : leadLinks) {
            Id contactId = leadToContact.get(link.LinkedEntityId);
            if (contactId == null) {
                continue;
            }
            contactIds.add(contactId);
            docIds.add(link.ContentDocumentId);
        }
        if (contactIds.isEmpty() || docIds.isEmpty()) {
            return;
        }
        Set<String> existingKeys = new Set<String>();
        for (ContentDocumentLink link : [
            SELECT ContentDocumentId, LinkedEntityId
            FROM ContentDocumentLink
            WHERE LinkedEntityId IN :contactIds
            AND ContentDocumentId IN :docIds
        ]) {
            existingKeys.add(link.LinkedEntityId + ':' + link.ContentDocumentId);
        }
        List<ContentDocumentLink> toInsert = new List<ContentDocumentLink>();
        for (ContentDocumentLink link : leadLinks) {
            Id contactId = leadToContact.get(link.LinkedEntityId);
            if (contactId == null) {
                continue;
            }
            String key = contactId + ':' + link.ContentDocumentId;
            if (existingKeys.contains(key)) {
                continue;
            }
            ContentDocumentLink newLink = new ContentDocumentLink();
            newLink.LinkedEntityId = contactId;
            newLink.ContentDocumentId = link.ContentDocumentId;
            newLink.ShareType = 'V';
            newLink.Visibility = 'AllUsers';
            toInsert.add(newLink);
        }
        if (!toInsert.isEmpty()) {
            insert toInsert;
        }
    }

    private static Id getWazipQueueOwnerId(String sobjectType) {
        if (String.isBlank(sobjectType)) {
            return null;
        }
        if (wazipQueueOwnerIdsByType == null) {
            wazipQueueOwnerIdsByType = new Map<String, Id>();
            for (QueueSobject qs : [
                SELECT QueueId, SobjectType
                FROM QueueSobject
                WHERE Queue.Name = :WAZIP_QUEUE_NAME
                AND SobjectType IN ('Account', 'Contact')
            ]) {
                wazipQueueOwnerIdsByType.put(qs.SobjectType, qs.QueueId);
            }
        }
        return wazipQueueOwnerIdsByType.get(sobjectType);
    }
}
