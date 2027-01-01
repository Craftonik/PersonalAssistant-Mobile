"""Local smoke test, no Firebase credentials or external requests."""
from functools import partial
from http.server import ThreadingHTTPServer, SimpleHTTPRequestHandler
from pathlib import Path
from threading import Thread
from shutil import which
from playwright.sync_api import sync_playwright, expect
import json

root = Path(__file__).resolve().parents[1] / 'pwa'
server = ThreadingHTTPServer(('127.0.0.1',0),partial(SimpleHTTPRequestHandler,directory=str(root)))
Thread(target=server.serve_forever,daemon=True).start()
url=f'http://127.0.0.1:{server.server_port}/'
try:
    with sync_playwright() as p:
        browser=p.chromium.launch(executable_path=which('chromium') or None,headless=True,args=['--no-sandbox'])
        context=browser.new_context(viewport={'width':390,'height':844},is_mobile=True,has_touch=True)
        page=context.new_page()
        errors=[]
        page.on('pageerror',lambda e: errors.append(str(e)))
        page.goto(url)
        expect(page.get_by_role('heading',name='Dzień dobry!')).to_be_visible()
        page.get_by_role('button',name='Notatki').click()
        page.get_by_role('button',name='+ Dodaj wpis').click()
        page.locator('dialog input[name=title]').fill('Test bez internetu')
        page.locator('dialog textarea[name=body]').fill('Dane pozostają lokalne.')
        page.get_by_role('button',name='Zapisz wpis').click()
        expect(page.get_by_role('button',name='Test bez internetu')).to_be_visible()
        page.get_by_role('button',name='Test bez internetu').click()
        expect(page.get_by_text('Dane pozostają lokalne.',exact=True)).to_be_visible()
        page.get_by_role('button',name='Dodaj do ulubionych').click()
        expect(page.get_by_role('button',name='Usuń z ulubionych')).to_be_visible()
        page.get_by_role('button',name='Zamknij').click()
        page.locator('nav [data-page=search]').click()
        page.get_by_role('searchbox').fill('bez internetu')
        expect(page.get_by_role('button',name='★ Test bez internetu')).to_be_visible()
        page.locator('nav [data-page=settings]').click()
        page.get_by_role('button',name='Ustaw PIN').click()
        page.locator('dialog input[type=password]').nth(0).fill('1234')
        page.locator('dialog input[type=password]').nth(1).fill('1234')
        page.get_by_role('button',name='Zapisz',exact=True).click()
        expect(page.get_by_role('button',name='Zablokuj')).to_be_visible()
        page.get_by_role('button',name='Zablokuj').click()
        expect(page.get_by_role('button',name='Odblokuj')).to_be_visible()
        page.locator('main input[type=password]').fill('1234')
        page.get_by_role('button',name='Odblokuj').click()
        expect(page.get_by_role('heading',name='Ustawienia')).to_be_visible()
        page.get_by_role('button',name='Eksportuj').click()
        page.locator('dialog input[type=password]').fill('test-only-password-123')
        page.get_by_role('button',name='Zapisz kopię').click()
        expect(page.get_by_role('link',name='Pobierz zaszyfrowaną kopię')).to_be_visible()
        page.get_by_role('button',name='Zamknij').click()
        page.evaluate('navigator.serviceWorker.ready')
        page.wait_for_function('!!navigator.serviceWorker.controller')
        context.set_offline(True)
        page.reload(wait_until='load')
        expect(page.get_by_role('button',name='Odblokuj')).to_be_visible()
        page.locator('main input[type=password]').fill('1234')
        page.get_by_role('button',name='Odblokuj').click()
        expect(page.get_by_role('heading',name='Dzień dobry!')).to_be_visible()
        page.get_by_role('button',name='★ Test bez internetu').click()
        expect(page.get_by_text('Dane pozostają lokalne.',exact=True)).to_be_visible()
        assert not errors,errors
        print('PWA browser smoke test OK: note, search, favorites, PIN, encrypted export, offline reload.')
        browser.close()
finally:
    server.shutdown()
