"""Personal Assistant: interoperable encrypted device registry v1.
This is cooperative client-side unlink, not per-device Firebase auth.
"""
import re
from datetime import datetime, timezone
from urllib.parse import urlencode
import sync_engine as se

VERSION="0.10+registry-1"
class DeviceRevoked(RuntimeError):
    def __init__(self):super().__init__("To urządzenie zostało odłączone. Zaloguj się ponownie, aby je zarejestrować.")

def valid_id(id):return isinstance(id,str) and re.fullmatch(r"[a-f0-9]{32}",id) is not None
def key(id):return "device-v1:"+id
def payload(name,last_seen=None):
    return {"v":1,"name":name,"platform":"Windows","version":VERSION,
            "last_seen":last_seen or datetime.now(timezone.utc).isoformat()}
def validate(id,p,revoked,revision):
    if not valid_id(id) or not isinstance(p,dict) or set(p)!={"v","name","platform","version","last_seen"} or p["v"]!=1 or type(revoked)!=bool or not isinstance(revision,str) or not revision:
        raise ValueError("Nieprawidłowy wpis urządzenia.")
    if not isinstance(p["name"],str) or not p["name"].strip() or len(p["name"])>80 or p["platform"] not in ("Windows","iPhone","Android","PWA","Flutter") or not isinstance(p["version"],str) or len(p["version"])>30:
        raise ValueError("Nieprawidłowa nazwa lub platforma urządzenia.")
    try:
        t=datetime.fromisoformat(p["last_seen"].replace("Z","+00:00"))
        if t.tzinfo is None:raise ValueError()
    except Exception:raise ValueError("Nieprawidłowy czas urządzenia.") from None
    return dict(p,id=id,revoked=revoked,revision=revision)

class Registry:
    def __init__(self,cloud,request=se.request):
        self.cloud=cloud;self.request=request
        self.collection=cloud.root+"/"+cloud.collection.rsplit("/",1)[0]+"/devices"
    def call(self,path,method="GET",body=None):
        return self.request(self.cloud.url+path,method,body,token=self.cloud.token)
    def decode(self,doc):
        id=doc["name"].rsplit("/",1)[1]
        if not valid_id(id):raise ValueError("Nieprawidłowy identyfikator urządzenia.")
        fields=doc["fields"];cipher=fields["cipher"]["stringValue"]
        if len(cipher)>6000:raise ValueError("Zbyt duży wpis urządzenia.")
        return validate(id,self.cloud.crypto.decrypt(key(id),cipher),fields["revoked"]["booleanValue"],doc["updateTime"])
    def get(self,id):
        if not valid_id(id):raise ValueError("Nieprawidłowy identyfikator urządzenia.")
        try:return self.decode(self.call(self.collection+"/"+id))
        except se.APIError as e:
            if e.status==404:return None
            raise
    def put(self,id,p,revoked,revision=None):
        validate(id,p,revoked,revision or "new")
        cipher=self.cloud.crypto.encrypt(key(id),p)
        self.call(self.cloud.root+":commit","POST",{"writes":[{"update":{"name":self.collection+"/"+id,"fields":{"cipher":{"stringValue":cipher},"revoked":{"booleanValue":revoked}}},"currentDocument":{"updateTime":revision} if revision else {"exists":False}}]})
    def heartbeat(self,id,name,enrolled):
        old=self.get(id)
        if old and old["revoked"] or old is None and enrolled:raise DeviceRevoked()
        if old and old["name"]==name and old["version"]==VERSION:
            t=datetime.fromisoformat(old["last_seen"].replace("Z","+00:00"))
            if 0<=(datetime.now(timezone.utc)-t).total_seconds()<300:return
        try:self.put(id,payload(name),False,old["revision"] if old else None)
        except se.APIError as e:
            if e.status not in (403,409,412) and e.reason not in ("FAILED_PRECONDITION","ABORTED","ALREADY_EXISTS"):raise
            current=self.get(id)
            if current and current["revoked"] or current is None and enrolled:raise DeviceRevoked()
            if not current or current["name"]!=name:raise
    def list(self):
        out=[];page=""
        while True:
            args={"pageSize":100}
            if page:args["pageToken"]=page
            r=self.call(self.collection+"?"+urlencode(args))
            for doc in r.get("documents",[]):
                out.append(self.decode(doc))
                if len(out)>1000:raise ValueError("Za dużo urządzeń.")
            page=r.get("nextPageToken")
            if not page:return sorted(out,key=lambda d:datetime.fromisoformat(d["last_seen"].replace("Z","+00:00")),reverse=True)
    def revoke(self,id,own):
        if id==own:raise ValueError("Odłącz bieżące urządzenie w ustawieniach.")
        d=self.get(id)
        if d is None:raise ValueError("Urządzenie już niedostępne.")
        if d["revoked"]:return
        p={k:d[k] for k in ("v","name","platform","version","last_seen")}
        self.put(id,p,True,d["revision"])
