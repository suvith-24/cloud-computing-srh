# Kubernetes: the event generator on a cluster

Session 4, run on 2026-12-12. **Zero-cost run:** instead of a GKE cluster and Artifact Registry (one e2-standard-4 node is roughly $0.15–0.20 an hour, paid from free-trial credit), I ran the same image and the same manifests on **minikube, a one-node Kubernetes cluster inside Cloud Shell**, which is free. The image was loaded into the cluster with `minikube image load` instead of `docker push`, so `k8s/generator.yaml` uses `image: generator:v1` with `imagePullPolicy: IfNotPresent`; the GKE path is kept in a comment. Everything from `kubectl apply` onwards is identical on GKE.

## Pods

```
NAME                         READY   STATUS    RESTARTS   AGE   IP            NODE       NOMINATED NODE   READINESS GATES
generator-5cb89966b4-vd7zf   1/1     Running   0          9s    10.244.0.10   minikube   <none>           <none>
```

## Rollout history

```
deployment.apps/generator 
REVISION  CHANGE-CAUSE
2         <none>
3         <none>
```

Revision 1 (MODE=both, RATE=1) became revision 3 when I rolled back from revision 2 (MODE=air, RATE=5): `rollout undo` re-applies an old pod template as a new revision. Putting the values back in the file and applying again changed nothing, because the template already matched.

## What happened when I deleted the pod

```
old pod: generator-5cb89966b4-k6sp2  ->  new pod: generator-5cb89966b4-cxk67  (about 2 s)
NAME                         READY   STATUS    RESTARTS   AGE
generator-5cb89966b4-cxk67   1/1     Running   0          2s
```

I deleted the only pod, and a new one with a new name was running a few seconds later, without me restarting anything. The Deployment declares *one replica*; its ReplicaSet controller saw zero running, so it created one. Kubernetes keeps comparing the **desired state** (my YAML) with the **actual state** and acts on the difference, which is why a crashed or deleted pod heals itself.

## Stretch: Job, broken image, starved memory

- **Job:** `batch --days 7` ran once to completion (`kubectl get jobs`: `generator-batch Complete 1/1 4s 4s`). Its files were written to an `emptyDir` volume, so they disappeared with the pod.
- **Tag v2 that does not exist:** the new pod showed `ImagePullBackOff` in `kubectl get pods` while the old pod kept `Running`, because a rolling update only stops old pods once new ones are ready. `rollout undo` fixed it.
- **8Mi of memory:** the pod showed `OOMKilled` in `kubectl get pods`; `describe` shows the container being killed for exceeding its memory limit (OOMKilled). Applying the file again restored 64Mi/128Mi.

## Standard or Autopilot for Vertex Auto Parts?

**Autopilot.** Vertex's budget is $150 a month and its live layer is small (one generator, later a Pub/Sub consumer). Autopilot bills for the CPU and memory the pods request (here 50m CPU and 64Mi, subject to a small per-pod minimum), while Standard bills for a whole e2-standard-4 node around the clock, most of which would sit idle. Autopilot also manages, patches and scales the nodes, which a one-person team cannot do well. Standard would win if we needed node-level control, such as Kafka's large persistent disks in Session 5, or many pods packed onto cheap nodes.
