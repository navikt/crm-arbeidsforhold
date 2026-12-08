/**
 * Composition root for the P360 adapter layer.
 * Keeps wiring explicit and allows constructor injection instead of service-location logic.
 *
 * @author Kenneth Sørensen
 * @since 2026-09
 * @group P360 Adapter
 */
public with sharing class P360_AdapterFactory {
    private final P360_IRpcClient rpcClient;
    private final P360_IArchiveAdapter archiveAdapter;

    /**
     * Creates a factory with a supplied RPC client.
     *
     * @param rpcClient RPC client to inject into the archive adapter.
     */
    public P360_AdapterFactory(P360_IRpcClient rpcClient) {
        this.rpcClient = rpcClient;
        this.archiveAdapter = new P360_ArchiveAdapter(rpcClient);
    }

    /**
     * Creates the default factory wiring. Org defaults choose the mock adapter, a configured
     * `Rpc_Client_Class__c`, or the standard HTTP RPC client, in that order.
     *
     * @throws P360_ConfigException When the configured RPC client class is missing or has the wrong type.
     */
    public P360_AdapterFactory() {
        P360_Integration_Setting__c settings = P360_Integration_Setting__c.getOrgDefaults();
        if (settings != null && settings.Use_Mock_Transport__c == true) {
            this.rpcClient = null;
            this.archiveAdapter = new P360_StubArchiveAdapter();
        } else {
            this.rpcClient = resolveRpcClient(settings);
            this.archiveAdapter = new P360_ArchiveAdapter(this.rpcClient);
        }
    }

    /**
     * Creates the archive adapter using constructor injection.
     *
     * @return P360 archive adapter instance.
     */
    public P360_IArchiveAdapter createArchiveAdapter() {
        return archiveAdapter;
    }

    /**
     * Returns the RPC client selected by org defaults.
     *
     * @return Configured RPC client.
     * @throws P360_ConfigException When mock transport is enabled or the configured client class is invalid.
     */
    public P360_IRpcClient createRpcClient() {
        if (rpcClient == null) {
            throw new P360_ConfigException('The P360 mock transport does not provide a live RPC client.');
        }
        return rpcClient;
    }

    private static P360_IRpcClient resolveRpcClient(P360_Integration_Setting__c settings) {
        String configuredClass = settings == null ? null : settings.Rpc_Client_Class__c;
        if (String.isBlank(configuredClass)) {
            return new P360_RpcClient();
        }
        return instantiateRpcClient(configuredClass.trim());
    }

    private static P360_IRpcClient instantiateRpcClient(String className) {
        System.Type clientType = System.Type.forName(className);
        Object instance;
        try {
            instance = clientType == null ? null : clientType.newInstance();
        } catch (System.TypeException instantiationError) {
            instance = null;
        }
        if (!(instance instanceof P360_IRpcClient)) {
            throw new P360_ConfigException('Configured P360 RPC client class is not a P360_IRpcClient: ' + className);
        }
        return (P360_IRpcClient) instance;
    }
}
