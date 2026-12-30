## v0.3.5

Versiune 0.3.5+37.

- Aspect nou „frosted grey liquid glass” pentru butoane, tab bar și controale.
- Butonul lung Start se împarte animat în Pause/Resume și Stop; fundalul gri
  rămas lângă Stop a fost eliminat.
- Tab bar: comutare prin swipe pe capsulă și etichete mai lizibile peste hartă.
- Popup-ul pârtiilor și lifturilor nu mai afișează ID-uri interne, are o zonă de
  atingere mai mare și se închide corect.
- Pârtiile se încarcă doar pentru stațiunea curentă (Sölden, Ischgl) sau zona
  vizibilă, cu cache în memorie și pe disc.
- Schimbarea tab-urilor este mai fluidă, iar camera hărții rămâne unde ai
  lăsat-o când revii pe Map.
- Live Share mai fluid: camera ignoră micile variații GPS și urmărește prietenul
  fără animații suprapuse.

# Krvr 0.3.4+36

- Live Share pornește și se oprește automat cu sesiunea; pinurile compacte
  permit urmărirea unui prieten cu camera hărții.
- Traseele GPS sunt afișate separat pentru fiecare coborâre.
- Recordurile personale de viteză peste 50 km/h au un ecran festiv.
- Tipografie actualizată pentru logo și titluri; titlul de bun venit este centrat.
- Îmbunătățiri pentru clasamentul prietenilor și configurarea Mapbox.

# Krvr 0.3.3+35

- Iconița Krvr actualizată pe platformele aplicației.

# Krvr 0.3.3+34

- Navigare înapoi cu edge-swipe și Predictive Back pe Android.
- Sheet-ul Stats din History nu mai coboară sub poziția inițială; conținutul
  scrollabil are un fade discret la margini.
- Conectarea și administrarea Strava sunt disponibile în Account, fără card
  duplicat în Me.

# Krvr 0.3.1

- Tokenul public Mapbox este inclus în buildul de release, cu verificare explicită.
- Updaterul selectează APK-ul corespunzător tag-ului de release.

# Krvr 0.3.0+31

- Diagnostic clar pentru lipsa tokenului public Mapbox și instrucțiuni pentru
  includerea lui în APK la compilare.

# Krvr 0.3.0

- Procesare extinsă a pârtiilor: filtre mai permisive, conversie pentru
  `LineString`, `MultiLineString`, `Polygon` și `MultiPolygon`, buffer implicit
  de 1.500 m la utilizarea unui bounding box și contoare pentru intrări și
  motive de excludere.
- Conexiuni colorate după dificultate și categorie neagră păstrată pentru
  `black`, `expert`, `severe` și `noir`.
- Afișare/ascundere parolă, card persistent pentru pârtia selectată, căutare în
  History cu date `dd.MM.yyyy` și atribuire Mapbox păstrată.
- Markere 3D squircle pentru prieteni, cu accente portocalii și de stare;
  centrare și navigare orientativă folosind instalații și pârtii din datele
  locale.
- Partajare adaptivă a locației: interval normal de 10 minute, bump la
  interacțiune și fereastră live de 5 minute. Locația proprie are marker
  circular, fără săgeată, aliniat cu ecranul.
- Conectare Strava OAuth, export GPX și auto-upload cu coadă de retry; funcțiile
  Firebase sunt pregătite pentru configurare și deploy, fără secrete în cod.

## Limitări cunoscute

- Raportarea pipeline-ului nu contorizează încă toate geometriile nesuportate;
  un segment care traversează bounding box-ul fără niciun vârf în zona cu
  buffer poate fi exclus.
- Navigarea către prieteni este orientativă, nu o rută calculată pe un graf
  conectat. Actualizările în fundal depind de permisiuni și de Android.
- Strava necesită configurarea și publicarea Firebase Functions și nu a fost
  verificat cap-coadă cu un cont real. Dacă răspunsul unui upload se pierde,
  verifică Strava înainte de a reîncerca, pentru a evita duplicatele.
