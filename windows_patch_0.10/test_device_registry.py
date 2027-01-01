import json,unittest
from pathlib import Path
import sync_engine as se
import device_registry as dr

class RegistryTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.fixture=json.loads((Path(__file__).parent.parent/"pwa-tests"/"device-vector.json").read_text(encoding="utf-8"))
        v=cls.fixture
        cls.crypto=se.Crypto(v["project"],v["uid"],v["password"])
    def setUp(self):
        self.docs={};self.writes=0
        self.cloud=se.Firestore({"project":self.fixture["project"],"uid":self.fixture["uid"]},"fake",self.crypto)
        self.r=dr.Registry(self.cloud,self.call)
    def call(self,url,method="GET",body=None,token=None):
        if url.endswith(":commit"):
            w=body["writes"][0];doc=w["update"];id=doc["name"].rsplit("/",1)[1];old=self.docs.get(id);pre=w["currentDocument"]
            if pre.get("exists") is False and old or "updateTime" in pre and (not old or old["updateTime"]!=pre["updateTime"]):raise se.APIError(409,"ABORTED")
            if old and old["fields"]["revoked"]["booleanValue"]:raise se.APIError(403,"PERMISSION_DENIED")
            self.writes+=1;self.docs[id]={**doc,"updateTime":str(self.writes)}
            return {}
        if "?" in url:return {"documents":list(self.docs.values())}
        id=url.rsplit("/",1)[1]
        if id not in self.docs:raise se.APIError(404,"NOT_FOUND")
        return self.docs[id]
    def test_interop(self):
        v=self.fixture
        self.assertEqual(self.crypto.decrypt(dr.key(v["id"]),v["cipher"]),v["payload"])
        with self.assertRaises(ValueError):self.crypto.decrypt(v["id"],v["cipher"])
    def test_lifecycle(self):
        id=self.fixture["id"]
        self.r.heartbeat(id,"PC",False);self.assertEqual(self.writes,1)
        self.r.heartbeat(id,"PC",True);self.assertEqual(self.writes,1)
        self.r.heartbeat(id,"Laptop",True);self.assertEqual(self.writes,2)
        self.assertEqual(self.r.list()[0]["name"],"Laptop")
        with self.assertRaises(ValueError):self.r.revoke(id,id)
        other="a"*32;self.r.revoke(id,other)
        self.assertTrue(self.r.get(id)["revoked"])
        with self.assertRaises(dr.DeviceRevoked):self.r.heartbeat(id,"Laptop",True)
        with self.assertRaises(dr.DeviceRevoked):self.r.heartbeat(other,"Nieznane",True)
        self.assertEqual(self.writes,3)

if __name__=="__main__":unittest.main()
