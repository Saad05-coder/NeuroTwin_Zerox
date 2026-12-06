"""Start a temporary, authenticated HTTPS viewer for your own phone on private Wi-Fi."""
import argparse
from pathlib import Path
from secrets import token_urlsafe
import subprocess
from tempfile import TemporaryDirectory
import os
import uvicorn
from app.mobile_preview import create_app, private_ip, ROOT

def issue_certificate(folder, ip):
    folder = Path(folder)
    ca_key, ca = folder/'ca.key', folder/'NeuroTwin-Local-CA.crt'
    key, csr, cert, ext = (folder/n for n in ('server.key','server.csr','server.crt','server.ext'))
    def ssl(*args):
        subprocess.run(['openssl',*map(str,args)],check=True,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
    ssl('req','-x509','-newkey','rsa:2048','-nodes','-keyout',ca_key,'-out',ca,'-days','2','-sha256','-subj','/CN=NeuroTwin temporary local test CA','-addext','basicConstraints=critical,CA:TRUE,pathlen:0','-addext','keyUsage=critical,keyCertSign,cRLSign')
    ssl('req','-newkey','rsa:2048','-nodes','-keyout',key,'-out',csr,'-subj',f'/CN={ip}')
    ext.write_text(f'basicConstraints=critical,CA:FALSE\nkeyUsage=critical,digitalSignature,keyEncipherment\nextendedKeyUsage=serverAuth\nsubjectAltName=IP:{ip}\n')
    ssl('x509','-req','-in',csr,'-CA',ca,'-CAkey',ca_key,'-CAcreateserial','-out',cert,'-days','2','-sha256','-extfile',ext)
    ca_key.unlink() # No reusable signing key remains.
    ssl('verify','-CAfile',ca,'-verify_ip',ip,cert)
    # DER form is easy to transfer and import on phones; keep PEM for verification.
    ssl('x509','-in',ca,'-outform','DER','-out',folder/'NeuroTwin-Local-CA.cer')
    return cert,key,folder/'NeuroTwin-Local-CA.cer'

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--ip',required=True,help='Laptop private Wi-Fi IPv4')
    args=parser.parse_args()
    ip=private_ip(args.ip)
    if not all((ROOT/p).is_file() for p in ('subject.glb','twin_viewer.html')):
        parser.error('Rebuild and install the viewer first.')
    token=token_urlsafe(24)
    os.umask(0o077)
    with TemporaryDirectory(prefix='neurotwin-mobile-') as tmp:
        cert,key,ca=issue_certificate(tmp,ip)
        print(f'\nPhone URL: https://{ip}:8443/twin/\nPairing code: {token}\nPublic CA certificate to transfer to your own phone: {ca}\nOnly transfer the .cer file. Remove trust after testing.\nPress Ctrl+C to stop.\n',flush=True)
        uvicorn.run(create_app(ip,token),host=ip,port=8443,ssl_certfile=str(cert),ssl_keyfile=str(key),ws_max_size=262144,proxy_headers=False,access_log=False,workers=1)
if __name__=='__main__': main()
