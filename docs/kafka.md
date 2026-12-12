# Kafka: ocean events on a three-broker cluster

Session 5, run on 2026-12-12. **Zero-cost run:** the course runs Kafka on the GKE cluster with three 10 GB Compute Engine disks (hourly node, about €3 a month of disks). I ran the same Strimzi operator, the same `kafka-cluster.yaml` (3 nodes, each controller and broker, `replication.factor 3`, `min.insync.replicas 2`), the same topic and the same producer on **minikube inside Cloud Shell**, which is free. The volumes are minikube's local storage instead of Compute Engine disks, and the producer image `generator:v2` was loaded into the cluster instead of pushed to Artifact Registry (`kafka/producer.yaml` keeps the GKE path in a comment).

## Where one shipment's events land

Every event of shipment **LIVE-SHP05-7be4dc-000106** (9 events, read from the whole topic):

```
Partition:2	Offset:169	LIVE-SHP05-7be4dc-000106	{"schema_version": 1, "event_id": "48c3264e-9d09-4c47-9955-cae2df7ee51a", "shipment_id": "LIVE-SHP05-7be4dc-000106", "ship
Partition:2	Offset:188	LIVE-SHP05-7be4dc-000106	{"schema_version": 1, "event_id": "e507a06a-9951-415f-92f8-e1d47f1bbb13", "shipment_id": "LIVE-SHP05-7be4dc-000106", "ship
Partition:2	Offset:222	LIVE-SHP05-7be4dc-000106	{"schema_version": 1, "event_id": "21c8511a-37dc-40d2-a02f-f35641b97119", "shipment_id": "LIVE-SHP05-7be4dc-000106", "ship
Partition:2	Offset:233	LIVE-SHP05-7be4dc-000106	{"schema_version": 1, "event_id": "896dde1c-5fa4-44b9-b456-091b06fca5e2", "shipment_id": "LIVE-SHP05-7be4dc-000106", "ship
Partition:2	Offset:234	LIVE-SHP05-7be4dc-000106	{"schema_version": 1, "event_id": "738b565a-f7b3-49b3-8ea8-13689b436f69", "shipment_id": "LIVE-SHP05-7be4dc-000106", "ship
Partition:2	Offset:248	LIVE-SHP05-7be4dc-000106	{"schema_version": 1, "event_id": "61c3920a-e742-4fda-9d37-bd95141973d2", "shipment_id": "LIVE-SHP05-7be4dc-000106", "ship
Partition:2	Offset:261	LIVE-SHP05-7be4dc-000106	{"schema_version": 1, "event_id": "17ce7413-1ff7-4152-bbc7-8b60ae15fd67", "shipment_id": "LIVE-SHP05-7be4dc-000106", "ship
Partition:2	Offset:269	LIVE-SHP05-7be4dc-000106	{"schema_version": 1, "event_id": "b00aa2fb-cfbe-4485-b4bf-6909c35bca8f", "shipment_id": "LIVE-SHP05-7be4dc-000106", "ship
Partition:2	Offset:270	LIVE-SHP05-7be4dc-000106	{"schema_version": 1, "event_id": "5199f318-0610-45d6-a7fb-117ac652b0cc", "shipment_id": "LIVE-SHP05-7be4dc-000106", "ship
```

All 9 are on **partition 2**. Across the whole topic (1625 events, 252 shipment IDs): 252 keys on 1 partition(s). The producer uses the shipment ID as the message **key**, and Kafka picks the partition from a hash of the key, so every event of one shipment goes to the same partition and stays in order there. Across partitions there is no order, which is fine because nobody needs the order of two different shipments.

## Topic while a broker was down

```
Topic: ocean-events	TopicId: ALM_nXH1TGqxd0SOJXE1Qg	PartitionCount: 3	ReplicationFactor: 3	Configs: min.insync.replicas=2,retention.ms=2592000000
	Topic: ocean-events	Partition: 0	Leader: 2	Replicas: 2,0,1	Isr: 2,0	Elr: 	LastKnownElr: 
	Topic: ocean-events	Partition: 1	Leader: 0	Replicas: 0,1,2	Isr: 0,2	Elr: 	LastKnownElr: 
	Topic: ocean-events	Partition: 2	Leader: 2	Replicas: 1,2,0	Isr: 2,0	Elr: 	LastKnownElr: 
```

After it came back:

```
Topic: ocean-events	TopicId: ALM_nXH1TGqxd0SOJXE1Qg	PartitionCount: 3	ReplicationFactor: 3	Configs: min.insync.replicas=2,retention.ms=2592000000
	Topic: ocean-events	Partition: 0	Leader: 2	Replicas: 2,0,1	Isr: 0,1,2	Elr: 	LastKnownElr: 
	Topic: ocean-events	Partition: 1	Leader: 0	Replicas: 0,1,2	Isr: 0,1,2	Elr: 	LastKnownElr: 
	Topic: ocean-events	Partition: 2	Leader: 2	Replicas: 1,2,0	Isr: 0,1,2	Elr: 	LastKnownElr: 
```

When I deleted `freight-dual-1`, broker 1 dropped out of the **Isr** (in-sync replicas) and every partition it led got a new leader from the remaining replicas. The producer did not fail: each partition still had two in-sync copies, which is exactly `min.insync.replicas = 2`, so writes were still accepted (producer log during the outage: `kafka sink: 920 events sent to ocean-events`). Strimzi recreated the pod on its old volume, the broker caught up from the leaders and rejoined the Isr, with no data lost and no manual restart.

## Consumer group ops-dashboard before and after the reset

Before (after reading 50 events, then the producer kept writing):

```

Consumer group 'ops-dashboard' has no active members.

GROUP           TOPIC           PARTITION  CURRENT-OFFSET  LOG-END-OFFSET  LAG             CONSUMER-ID     HOST            CLIENT-ID
ops-dashboard   ocean-events    0          0               400             400             -               -               -
ops-dashboard   ocean-events    1          0               324             324             -               -               -
ops-dashboard   ocean-events    2          50              278             228             -               -               -
```

After `--reset-offsets --to-earliest --execute`:

```

Consumer group 'ops-dashboard' has no active members.

GROUP           TOPIC           PARTITION  CURRENT-OFFSET  LOG-END-OFFSET  LAG             CONSUMER-ID     HOST            CLIENT-ID
ops-dashboard   ocean-events    0          0               411             411             -               -               -
ops-dashboard   ocean-events    1          0               325             325             -               -               -
ops-dashboard   ocean-events    2          0               282             282             -               -               -
```

Reading does not delete anything: the topic keeps events for 30 days (`retention.ms=2592000000`) and a group only stores its position. Resetting moved `CURRENT-OFFSET` back to 0, so the **LAG** became the whole topic: the group can now replay everything. That is what Kappa relies on: fix the code, rewind, rebuild the output.

## Stretch

- **Two brokers down, `acks=all`:** the write failed. The console producer got `Error: NOT_ENOUGH_REPLICAS` from the leader of `ocean-events-1` 3 times (one try plus retries), then gave up with `ERROR Error when sending message to topic ocean-events`. With only one in-sync replica left, below `min.insync.replicas = 2`, Kafka refuses the write instead of accepting data that one more failure would lose. Refusing is better: the producer knows it must retry, while a silently lost event would never be noticed.
- **Compacted topic `shipment-status`** (`cleanup.policy=compact`) keeps only the latest event per key. The ops dashboard could read it at start-up to get the current status of every shipment, without replaying 30 days of history.
- **3 → 6 partitions:** keys sent before and after the change (key, value, partition):

```
  Option --property is deprecated and will be removed in a future version. Use --formatter-property instead.
SHIP-A after Partition:3
SHIP-A before Partition:0
SHIP-B after Partition:4
SHIP-B before Partition:1
SHIP-C after Partition:3
SHIP-C before Partition:0
SHIP-D after Partition:5
SHIP-D before Partition:2
SHIP-E after Partition:2
SHIP-E before Partition:2
SHIP-F after Partition:1
SHIP-F before Partition:1
SHIP-G after Partition:4
SHIP-G before Partition:1
SHIP-H after Partition:5
SHIP-H before Partition:2
```

  **6 of 8 keys** landed on a different partition after the change, because the partition is `hash(key) mod number-of-partitions`. Events of one key written before and after now sit on two partitions, so their order is no longer guaranteed. Choose the partition count up front; never add partitions to a topic whose per-key order matters without draining it first.

## Managed or self-run Kafka for Vertex Auto Parts?

| | Self-run on GKE (Strimzi) | Managed (Google Managed Service for Apache Kafka, Confluent Cloud, MSK) |
|---|---|---|
| Cost | Node(s) + 3 disks around the clock; cheaper per GB at scale | Paid per vCPU/throughput/storage hour; a small cluster alone can exceed a $150 budget |
| Effort | We run upgrades, broker failures, disks and monitoring | Provider runs brokers, patches, scaling, replication |
| Control | Every config, version and plugin | Limited to what the provider exposes |

**For Vertex: neither, for now.** At one shipper's volume (a few events a second), both Kafka options cost a large share of $150 a month for capacity we would not use. **Pub/Sub** (Session 6) gives the same decoupling and replay-by-retention with pay-per-message pricing and no brokers to run. If volume or the need for Kafka's ecosystem grows, a managed Kafka beats self-run for a small team, because broker failures like the one above would otherwise be our on-call problem.
