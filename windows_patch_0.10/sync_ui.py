"""Opt-in Firebase sync controls; network work stays off the Qt GUI thread."""
import json,time,uuid
from datetime import datetime, timezone
from PySide6.QtCore import QTimer,QThread,Signal,Qt
from PySide6.QtWidgets import *
from v03_ui import button,desc
import sync_engine as se
import device_registry as dr
import mail_account

SERVICE="PersonalAssistant.Sync"
POLL_SECONDS=30
LOCAL_CHECK_MS=1500

def account_id(config):return config["project"]+":"+config["uid"]
def read_secret(config):
    raw=mail_account.vault().get_password(SERVICE,account_id(config))
    if not raw:raise RuntimeError("Zaloguj ponownie synchronizację w Ustawieniach.")
    return json.loads(raw)
def write_secret(config,secret):
    mail_account.vault().set_password(SERVICE,account_id(config),json.dumps(secret,ensure_ascii=False))

class SyncWorker(QThread):
    result=Signal(object,bool)
    def __init__(self,fn,parent=None):super().__init__(parent);self.fn=fn
    def run(self):
        try:self.result.emit(self.fn(),True)
        except Exception as e:self.result.emit(str(e),False)

class SyncMixin:
    def init_cloud_sync(self):
        se.init_schema(self.s.db)
        self.cloud_worker=None;self.cloud_result=None;self.cloud_head=None;self.cloud_auth=None;self.cloud_registry_retry=0
        self.cloud_revision=se.local_revision(self.s.db);self.cloud_last_attempt=0
        self.cloud_status="Synchronizacja wyłączona" if not self.s.setting("sync_enabled",False) else "Oczekiwanie na synchronizację"
        self.cloud_timer=QTimer(self);self.cloud_timer.timeout.connect(self.cloud_watch);self.cloud_timer.start(LOCAL_CHECK_MS)
        QTimer.singleShot(2000,self.cloud_tick)
    def cloud_status_text(self,text):
        self.cloud_status=text
        if self.page=="Ustawienia" and hasattr(self,"cloud_label"):
            try:self.cloud_label.setText(text)
            except RuntimeError:pass
    def cloud_settings(self,form):
        form.addRow(QLabel("Synchronizacja między urządzeniami"))
        self.cloud_label=desc(self.cloud_status);form.addRow(self.cloud_label)
        config=self.s.setting("sync_config",{})
        if config:form.addRow(desc("Konto: "+config.get("email","") + " • Projekt: "+config.get("project","")))
        form.addRow(button("Skonfiguruj Firebase / zaloguj",self.cloud_configure))
        toggle=QCheckBox("Synchronizuj automatycznie");toggle.setChecked(self.s.setting("sync_enabled",False));toggle.setEnabled(bool(config));toggle.toggled.connect(self.cloud_toggle);form.addRow(toggle)
        form.addRow(desc("Zmiany lokalne są wysyłane po zapisie; zmiany z innych urządzeń sprawdzamy co ok. 30 sekund. Działa również w tle (także przy blokadzie PIN), kiedy aplikacja jest uruchomiona i ma połączenie z internetem."))
        form.addRow(button("Synchronizuj teraz",self.cloud_manual))
        form.addRow(button("Moje urządzenia",self.cloud_devices))
        form.addRow(button("Konflikty synchronizacji",self.cloud_conflicts))
        form.addRow(button("Wyloguj synchronizację na tym urządzeniu",self.cloud_disconnect))
        form.addRow(desc("Synchronizacja wpisów tekstowych organizera. Pliki, obrazy, poczta, sejf, klucze API i rozmowy AI pozostają lokalne."))
    def cloud_toggle(self,enabled):
        self.s.set("sync_enabled",bool(enabled));self.cloud_head=None
        self.cloud_status_text("Oczekiwanie na synchronizację" if enabled else "Synchronizacja wyłączona")
        if enabled:QTimer.singleShot(0,self.cloud_tick)
    def cloud_configure(self):
        if self.cloud_worker or self.cloud_result is not None:
            QMessageBox.information(self,"Synchronizacja","Poczekaj na zakończenie synchronizacji.");return
        previous=self.s.setting("sync_config",{});bound=self.s.setting("sync_account","")
        dlg=QDialog(self);dlg.setWindowTitle("Konfiguracja Firebase");dlg.resize(530,400);f=QFormLayout(dlg)
        project=QLineEdit(previous.get("project",""));api=QLineEdit(previous.get("api_key",""));email=QLineEdit(previous.get("email",""))
        password=QLineEdit();password.setEchoMode(QLineEdit.EchoMode.Password)
        phrase=QLineEdit();phrase.setEchoMode(QLineEdit.EchoMode.Password)
        for label,w in [("Project ID",project),("Web API Key",api),("E-mail Firebase",email),("Hasło logowania Firebase",password),("Wspólne hasło szyfrowania",phrase)]:f.addRow(label,w)
        f.addRow(desc("Wpisz co najmniej 12 znaków hasła szyfrowania (najlepiej długie, unikatowe hasło). Na wszystkich urządzeniach musi być identyczne. Nie można go odzyskać z chmury."))
        f.addRow(desc("W Firebase Console utwórz projekt Spark, Firestore oraz użytkownika Email/Password. Zastosuj dołączone reguły bezpieczeństwa z instrukcji."))
        f.addRow(desc("Dane organizera będą szyfrowane przed wysłaniem do Twojego projektu Firebase."))
        consent=QCheckBox("Wyrażam zgodę na synchronizację danych.");f.addRow(consent)
        def accept():
            try:se.validate_config(project.text(),api.text())
            except ValueError as e:QMessageBox.warning(dlg,"Firebase",str(e));return
            if len(phrase.text())<12 or not email.text().strip() or not password.text() or not consent.isChecked():
                QMessageBox.warning(dlg,"Firebase","Uzupełnij dane i potwierdź zgodę.");return
            if bound and not bound.startswith(project.text().strip()+":"):
                QMessageBox.warning(dlg,"Firebase","Ta lokalna baza jest już powiązana z innym projektem. Użyj tego samego projektu i konta.");return
            dlg.accept()
        f.addRow(button("Zaloguj i sprawdź połączenie",accept));f.addRow(button("Anuluj",dlg.reject))
        if dlg.exec()!=QDialog.DialogCode.Accepted:return
        args=(project.text(),api.text(),email.text().strip(),password.text());secret_phrase=phrase.text()
        def login():
            cfg,refresh,token=se.sign_in(*args)
            if bound and bound!=account_id(cfg):raise RuntimeError("Ta baza jest powiązana z innym kontem. Nie połączono.")
            crypto=se.Crypto(cfg["project"],cfg["uid"],secret_phrase)
            se.Firestore(cfg,token,crypto).check_key()
            secret={"refresh":refresh,"phrase":secret_phrase}
            write_secret(cfg,secret)
            return {"config":cfg,"token":token}
        self.cloud_status_text("Sprawdzanie połączenia i klucza…")
        self.cloud_start(login,self.cloud_login_done)
    def cloud_start(self,fn,handler):
        w=SyncWorker(fn,self);self.cloud_worker=w
        w.result.connect(handler,Qt.ConnectionType.QueuedConnection);w.finished.connect(self.cloud_finished,Qt.ConnectionType.QueuedConnection);w.start()
    def cloud_finished(self):
        w=self.cloud_worker;self.cloud_worker=None
        if w:w.deleteLater()
        if self.cloud_result is not None:QTimer.singleShot(0,self.cloud_apply)
    def cloud_login_done(self,result,ok):
        if not ok:
            self.cloud_status_text("Błąd konfiguracji: "+result);QMessageBox.warning(self,"Synchronizacja",result);return
        cfg=result["config"]
        self.s.set("sync_config",cfg);self.s.set("sync_account",account_id(cfg));self.s.set("sync_enabled",True)
        self.cloud_auth=(result["token"],time.monotonic()+3000);self.cloud_head=None;self.cloud_registry_retry=0
        self.cloud_status_text("Połączono. Oczekiwanie na pierwszą synchronizację.")
        if self.page=="Ustawienia":self.refresh()
        QTimer.singleShot(500,self.cloud_tick)
    def cloud_disconnect(self):
        if self.cloud_worker or self.cloud_result is not None:
            QMessageBox.information(self,"Synchronizacja","Poczekaj na zakończenie operacji.");return
        cfg=self.s.setting("sync_config",{})
        if not cfg:return
        if QMessageBox.question(self,"Synchronizacja","Wylogować na tym urządzeniu? Dane lokalne i w chmurze pozostaną. Ponownie zaloguj się na to samo konto.")!=QMessageBox.StandardButton.Yes:return
        self.s.set("sync_enabled",False)
        try:
            v=mail_account.vault()
            if v.get_password(SERVICE,account_id(cfg)):v.delete_password(SERVICE,account_id(cfg))
        except Exception as e:QMessageBox.warning(self,"Synchronizacja","Nie udało się usunąć tokenu z magazynu poświadczeń. Synchronizacja jest wyłączona.");return
        self.s.set("sync_config",{});self.s.set("sync_device_v1",{});self.cloud_auth=None;self.cloud_head=None;self.cloud_status_text("Wylogowano. Dane pozostają na urządzeniu.");self.refresh()
    def cloud_manual(self):
        if not self.s.setting("sync_config",{}):
            QMessageBox.information(self,"Synchronizacja","Najpierw skonfiguruj Firebase.");return
        if self.cloud_worker or self.cloud_result is not None:
            QMessageBox.information(self,"Synchronizacja","Synchronizacja już trwa.");return
        self.cloud_head=None;self.cloud_tick(manual=True)
    def cloud_watch(self):
        if self.quitting or self.cloud_worker:return
        if self.cloud_result is not None:self.cloud_apply();return
        if not self.s.setting("sync_enabled",False) or QApplication.activeModalWidget():return
        elapsed=time.monotonic()-self.cloud_last_attempt
        if elapsed>=POLL_SECONDS or (elapsed>=1.5 and se.local_revision(self.s.db)!=self.cloud_revision):
            self.cloud_tick()
    def _device_local(self,cfg):
        d=self.s.setting("sync_device_v1",{})
        if d.get("binding")!=account_id(cfg) or not dr.valid_id(d.get("id")):
            d={"binding":account_id(cfg),"id":uuid.uuid4().hex,"name":"Windows","enrolled":False}
            self.s.set("sync_device_v1",d)
        return dict(d)
    def _device_cloud(self,cfg,auth):
        secret=read_secret(cfg)
        if not auth or time.monotonic()>=auth[1]:
            new,token=se.refresh_token(cfg,secret["refresh"])
            if new!=secret["refresh"]:secret["refresh"]=new;write_secret(cfg,secret)
            token_info=(token,time.monotonic()+3000)
        else:token_info=auth
        cloud=se.Firestore(cfg,token_info[0],se.Crypto(cfg["project"],cfg["uid"],secret["phrase"]))
        return cloud,token_info
    def _device_guard(self,reg,d,force,retry):
        if not force and not d["enrolled"] and time.monotonic()<retry:return False
        try:reg.heartbeat(d["id"],d["name"],d["enrolled"])
        except se.APIError as e:
            if e.status==403 and not d["enrolled"]:return False
            raise
        d["enrolled"]=True;return True
    def _device_remote_disconnect(self):
        cfg=self.s.setting("sync_config",{})
        self.s.set("sync_enabled",False)
        self.cloud_auth=None;self.cloud_head=None
        # The tombstone remains; never silently recreate the old device ID.
        try:
            if cfg:
                v=mail_account.vault()
                if v.get_password(SERVICE,account_id(cfg)):v.delete_password(SERVICE,account_id(cfg))
        except Exception:
            self.cloud_status_text("Odłączono zdalnie. Wyłączono synchronizację; usuń lokalne dane logowania w ustawieniach.");return
        self.s.set("sync_config",{});self.s.set("sync_device_v1",{})
        self.cloud_status_text("Odłączono zdalnie. Dane pozostają lokalne. Zaloguj się ponownie, aby zarejestrować urządzenie.")
        if self.page=="Ustawienia":self.refresh()
    def cloud_devices(self,operation=None,value=None):
        if self.cloud_worker or self.cloud_result is not None:
            QMessageBox.information(self,"Urządzenia","Poczekaj na zakończenie synchronizacji.");return
        cfg=self.s.setting("sync_config",{})
        if not cfg or account_id(cfg)!=self.s.setting("sync_account",""):
            QMessageBox.information(self,"Urządzenia","Najpierw skonfiguruj Firebase.");return
        d=self._device_local(cfg);auth=self.cloud_auth
        def job():
            cloud,token_info=self._device_cloud(cfg,auth);reg=dr.Registry(cloud)
            try:
                cloud.check_key()
                if not self._device_guard(reg,d,True,0):return {"error":"Zaktualizuj reguły Firestore, aby włączyć listę urządzeń.","device":d,"auth":token_info}
                if operation=="rename":
                    reg.heartbeat(d["id"],value,True);d["name"]=value
                elif operation=="revoke":reg.revoke(value,d["id"])
                return {"rows":reg.list(),"device":d,"auth":token_info}
            except dr.DeviceRevoked:return {"revoked":True}
            except Exception as e:return {"error":str(e),"device":d,"auth":token_info}
        self.cloud_start(job,self._device_list_done)
    def _device_list_done(self,result,ok):
        if not ok:QMessageBox.warning(self,"Urządzenia",result);return
        if result.get("revoked"):self._device_remote_disconnect();return
        self.s.set("sync_device_v1",result["device"]);self.cloud_auth=result["auth"]
        if result.get("error"):QMessageBox.warning(self,"Urządzenia",result["error"]);return
        # Queue modal UI after the worker finishes.
        QTimer.singleShot(50,lambda:self._device_dialog(result["rows"],result["device"]))
    def _device_dialog(self,rows,own):
        if self.quitting or self.locked:return
        dlg=QDialog(self);dlg.setWindowTitle("Moje urządzenia");dlg.resize(620,450);l=QVBoxLayout(dlg)
        l.addWidget(desc("Ostatnia aktywność jest przybliżona. Odłączenie nie usuwa danych i nie unieważnia wspólnego konta Firebase."))
        table=QListWidget();l.addWidget(table)
        for d in rows:
            t=datetime.fromisoformat(d["last_seen"].replace("Z","+00:00"))
            active=0<=(datetime.now(timezone.utc)-t).total_seconds()<600
            state="Odłączone" if d["revoked"] else "Ostatnio aktywne" if active else "Brak niedawnej aktywności"
            text=f"{d['name']}"+(" (ten komputer)" if d["id"]==own["id"] else "")+f" • {d['platform']} • {d['version']}\n{state} • {t.astimezone().strftime('%d.%m.%Y %H:%M')}"
            table.addItem(text)
        name=QLineEdit(own["name"]);name.setMaxLength(80);l.addWidget(name)
        action=[None,None]
        def rename():
            new=name.text().strip()
            if not new:QMessageBox.warning(dlg,"Urządzenia","Wpisz nazwę.");return
            action[:]=["rename",new];dlg.accept()
        def revoke():
            i=table.currentRow()
            if i<0:return
            d=rows[i]
            if d["id"]==own["id"] or d["revoked"]:QMessageBox.information(dlg,"Urządzenia","Wybierz inne, nieodłączone urządzenie.");return
            if QMessageBox.question(dlg,"Odłączenie",f"Odłączyć {d['name']}? Dane lokalne pozostaną.")!=QMessageBox.StandardButton.Yes:return
            action[:]=["revoke",d["id"]];dlg.accept()
        bar=QHBoxLayout();bar.addWidget(button("Zmień nazwę tego PC",rename));bar.addWidget(button("Odłącz wybrane",revoke));bar.addWidget(button("Zamknij",dlg.reject));l.addLayout(bar)
        if rows:table.setCurrentRow(0)
        if dlg.exec()==QDialog.DialogCode.Accepted and action[0]:QTimer.singleShot(100,lambda:self.cloud_devices(*action))
    def cloud_tick(self,manual=False):
        if self.cloud_result is not None:self.cloud_apply();return
        if self.cloud_worker or self.quitting or QApplication.activeModalWidget():return
        if not manual and not self.s.setting("sync_enabled",False):return
        cfg=self.s.setting("sync_config",{})
        if not cfg:return
        if account_id(cfg)!=self.s.setting("sync_account",""):
            self.cloud_status_text("Niezgodne konto. Zaloguj się ponownie.");return
        self.cloud_last_attempt=time.monotonic()
        try:
            snap=se.snapshot(self.s.db)
            self.cloud_revision=se.local_revision(self.s.db)
        except Exception as e:self.cloud_status_text("Błąd lokalnych danych: "+str(e));return
        head=self.cloud_head;auth=self.cloud_auth
        d=self._device_local(cfg);retry=self.cloud_registry_retry
        def job():
            cloud,token_info=self._device_cloud(cfg,auth)
            try:
                if not d['enrolled']:cloud.check_key()
                enrolled=self._device_guard(dr.Registry(cloud),d,manual,retry)
                result=se.exchange(cloud,snap,head)
                return {"result":result,"auth":token_info,"device":d,"registry":enrolled}
            except dr.DeviceRevoked:return {"revoked":True}
            except Exception as e:return {"error":str(e),"auth":token_info,"device":d}
        self.cloud_status_text("Synchronizowanie…")
        self.cloud_start(job,self.cloud_done)
    def cloud_done(self,data,ok):
        if not ok:
            self.cloud_auth=None;self.cloud_head=None;self.cloud_status_text("Błąd synchronizacji: "+data);return
        if data.get("revoked"):self._device_remote_disconnect();return
        self.s.set("sync_device_v1",data["device"]);self.cloud_auth=data["auth"]
        if data.get("error"):
            self.cloud_head=None;self.cloud_status_text("Błąd synchronizacji: "+data["error"]);return
        if data["registry"]:self.cloud_registry_retry=0
        elif time.monotonic()>=self.cloud_registry_retry:self.cloud_registry_retry=time.monotonic()+600
        self.cloud_result=data["result"]
        self.cloud_apply()
    def cloud_apply(self):
        if self.cloud_result is None or QApplication.activeModalWidget():return
        result=self.cloud_result;self.cloud_result=None
        try:
            before=se.local_revision(self.s.db)
            summary=se.apply_result(self.s.db,result)
            if before==self.cloud_revision:self.cloud_revision=se.local_revision(self.s.db)
            self.cloud_head=None if summary["deferred"] else result["head"]
            status=f"Synchronizacja: {time.strftime('%H:%M:%S')} • Konflikty: {summary['conflicts']} • Wpisy lokalne poza zakresem: {summary['skipped']}"
            if summary["deferred"]:status+=" • Czeka na ponowienie: "+str(summary["deferred"])
            self.cloud_status_text(status)
            if summary["applied"] and self.page not in ("Poczta","Asystent AI","Sejf","Ustawienia","Integracje"):
                self.refresh()
        except Exception as e:
            self.cloud_head=None;self.cloud_status_text("Nie zastosowano zmian: "+str(e))
    def cloud_conflicts(self):
        dlg=QDialog(self);dlg.setWindowTitle("Konflikty synchronizacji");dlg.resize(760,500);l=QVBoxLayout(dlg)
        rows=[dict(r) for r in self.s.db.execute("SELECT * FROM pa_sync_conflicts ORDER BY uid")]
        table=QListWidget();l.addWidget(table);details=QPlainTextEdit();details.setReadOnly(True);l.addWidget(details)
        def title(v):
            if v is None or v==se.PURGED:return "Usunięty / brak"
            return v["data"].get("title","Wpis")
        for r in rows:
            a=json.loads(r["local_value"]);b=json.loads(r["cloud_value"])
            table.addItem(f"Lokalnie: {title(a)} | Chmura: {title(b)}"+(" • wybrano "+r["decision"] if r["decision"] else ""))
        def show(i):
            if i>=0:
                a=json.loads(rows[i]["local_value"]);b=json.loads(rows[i]["cloud_value"])
                details.setPlainText("LOKALNIE\n"+json.dumps(a,ensure_ascii=False,indent=2)+"\n\nCHMURA\n"+json.dumps(b,ensure_ascii=False,indent=2))
        table.currentRowChanged.connect(show)
        def choose(choice):
            i=table.currentRow()
            if i<0:return
            r=rows[i]
            if QMessageBox.question(dlg,"Konflikt","Użyć wybranej wersji wpisu podczas następnej synchronizacji? Druga wersja zostanie zastąpiona.")!=QMessageBox.StandardButton.Yes:return
            with self.s.db:self.s.db.execute("UPDATE pa_sync_conflicts SET decision=? WHERE uid=? AND local_hash=? AND cloud_hash=?",(choice,r["uid"],r["local_hash"],r["cloud_hash"]))
            dlg.accept();self.cloud_head=None;QTimer.singleShot(0,self.cloud_tick)
        bar=QHBoxLayout();bar.addWidget(button("Zachowaj lokalną",lambda:choose("local")));bar.addWidget(button("Użyj wersji z chmury",lambda:choose("cloud")));bar.addWidget(button("Zamknij",dlg.reject));l.addLayout(bar)
        if rows:table.setCurrentRow(0)
        else:details.setPlainText("Brak konfliktów.")
        dlg.exec()
