"""Paths of the cockpit generator. Temporary files go to $CK_WORK (default /tmp/f35-cockpit)."""
import os
REPO=os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','..'))+'/'
WORK=os.environ.get('CK_WORK','/tmp/f35-cockpit').rstrip('/')+'/'
ORIG=os.path.join(os.path.dirname(os.path.abspath(__file__)),'orig/Models/')   # source geometry: tub, seat, pedals, PCD bezels, standby screen
os.makedirs(WORK+'dec',exist_ok=True)
