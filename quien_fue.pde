import processing.sound.*;
import processing.core.*;
import java.util.Random;  // Para generar patrones aleatorios
import java.util.concurrent.Semaphore;

// Para conectar con el server
import java.net.HttpURLConnection;
import java.net.URL;
import java.io.*;
import java.util.concurrent.ConcurrentLinkedQueue;

// Servidor funciones ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------

String SERVIDOR = "http://localhost:5000";   // en la tablet será la IP de la netbook
String ID_TABLET = "tablet1";   // pon un nombre distinto en cada tablet

int contadorVotos = 0;
ConcurrentLinkedQueue<String> pendientes = new ConcurrentLinkedQueue<String>();
boolean hiloIniciado = false;
Semaphore hayPendientes = new Semaphore(0);

String peticion(String metodo, String ruta, String cuerpo) {
  try {
    URL url = new URL(SERVIDOR + ruta);
    HttpURLConnection con = (HttpURLConnection) url.openConnection();
    con.setConnectTimeout(2000);
    con.setReadTimeout(2000);
    con.setRequestMethod(metodo);
    if (cuerpo != null) {
      con.setDoOutput(true);
      con.setRequestProperty("Content-Type", "application/json");
      OutputStream os = con.getOutputStream();
      os.write(cuerpo.getBytes("UTF-8"));
      os.close();
    }
    if (con.getResponseCode() != 200) return null;
    BufferedReader br = new BufferedReader(new InputStreamReader(con.getInputStream(), "UTF-8"));
    StringBuilder sb = new StringBuilder();
    String linea;
    while ((linea = br.readLine()) != null) sb.append(linea);
    br.close();
    return sb.toString();
  } catch (Exception e) {
    println("Error de red: " + e.getMessage());
    return null;
  }
}

void cargarDelServidor() {
  String texto = peticion("GET", "/resultados", null);
  if (texto != null) actualizarDesde(texto);
}

void actualizarDesde(String texto) {
  JSONObject json = parseJSONObject(texto);
  JSONArray filas = json.getJSONArray("resultados");
  for (int i = 0; i < 10; i++) {
    JSONArray fila = filas.getJSONArray(i);
    int suma = 0;
    for (int j = 0; j < 4; j++) {
      respuestas[i][j] = fila.getInt(j);
      suma += respuestas[i][j];
    }
    totalRespuestas[i] = suma;
  }
}

void enviarVoto(int p, int o) {
  contadorVotos++;
  String id = ID_TABLET + "-" + System.currentTimeMillis() + "-" + contadorVotos;
  JSONObject voto = new JSONObject();
  voto.setString("id", id);
  voto.setInt("pregunta", p);
  voto.setInt("opcion", o);
  voto.setString("tablet", ID_TABLET);
  pendientes.add(voto.toString());
  hayPendientes.release();  // Señalar que hay un voto pendiente
}

void procesarPendientes() { // Constantemente corriendo para ir subiendo los pendientes al servidor
  while (true) {
    hayPendientes.acquireUninterruptibly();  // Esperar hasta que haya un voto pendiente
    String voto = pendientes.peek();
    if (voto == null) {
      esperar(200);
      continue;
    }
    String respuesta = peticion("POST", "/votar", voto);
    if (respuesta != null) {
      pendientes.poll();             // se envió bien: sacarlo de la cola
      if (pendientes.isEmpty()) actualizarDesde(respuesta);
    } else {
      esperar(2000);            // falló: esperar y reintentar el mismo
      hayPendientes.release();  // Señalar que hay un voto pendiente para reintentar
    }
  }
}

void esperar(int ms) {
  try {Thread.sleep(ms);}
  catch (InterruptedException e){}
}

// ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------




String textoFinal =  "A lo largo de esta experiencia, has tomado decisiones basadas en una imagen, en un conjunto de rostros y en una pregunta. Quizás, sin darte cuenta, te has dejado llevar por características visibles: una sonrisa, la ropa, el peinado, o la expresión. Este es un reflejo de cómo, a diario, formamos juicios instantáneos de quienes nos rodean. Estos prejuicios, aunque sutiles, afectan nuestras interacciones. Decidimos cómo tratamos a los demás, a quiénes damos oportunidades y quiénes nos parecen confiables, todo en cuestión de segundos. Nuestro propósito es ayudarte a ser consciente de ellos.";
float textoFinalx;

//sonidos
SoundFile[] players;  // Reproductores de audio
float pitchOffset = 0.85;  // Control de cambio de pitch (Valor Normal)
float minPitch = 0.60;     // Valor mínimo del pitch
float maxPitch = 1.0;     // Valor máximo del pitch
float volumen = 0.3;

int botonObjetivoX, botonObjetivoY, botonObjetivoAncho = 200, botonObjetivoAlto = 50;

SoundFile sonidoBienvenida; //Crear un objeto de tipo SoundFile para la bienvenida
int tiempoInicio;  // Variable para almacenar el tiempo de inicio del delay
boolean sonidoReproducido = false;  // Bandera para saber si el sonido ya ha sido reproducido
boolean esperarParaReproducir = false;  // Bandera para saber si estamos esperando para reproducir

boolean reproducirMusica = false;

//GENERACION DE IMAGENES:

PImage[][] opciones = new PImage[10][4];           // Matriz de imágenes normales
PImage[][] opcionesSeleccionadas = new PImage[10][4]; // Matriz de imágenes seleccionadas
PImage[][] opcionesFinales = new PImage[10][4]; // Matriz de imágenes seleccionadas
int preguntaActual = 0;
String[] preguntas = {
  "¿Quién roba celulares en el colectivo?",
  "¿Quién manejó borracho después de una fiesta?",
  "¿Quién tiene mala higiene?",
  "¿Quién es una persona deshonesta?",
  "¿Quién es menos inteligente?",
  "¿Quién de estas personas es desconfiable?",
  "¿Quién vive en un barrio humilde?",
  "¿Quién es de escuela pública?",
  "¿Quién tiene varios hijos de distintos padres o madres?",
  "¿Quién no tiene trabajo?"
};

int[][] respuestas = new int[10][4]; // Contador para cada opción en cada pregunta
int[] totalRespuestas = new int[10]; // Total de respuestas para cada pregunta

boolean mostrarResultados = false;
boolean enPantallaInicio = false;
boolean enPantallaBienvenida = true; // Variable para controlar la pantalla de bienvenida
boolean pantallaFinalMostrada = false; // Para verificar si ya mostramos la pantalla final
boolean enPantallaObjetivo = false;
boolean enPantallaCreditos = false; // Para verificar si ya mostramos la pantalla de créditos

boolean opcionSeleccionada = false;
int opcionSeleccionadaIndex = -1; // Índice de la opción seleccionada
int margen = width*125/48/100;
int tiempoSeleccion;  // Tiempo en el que se seleccionó una opción
int tiempoEspera = 2000; // Tiempo de espera en milisegundos
PFont titulo;
PFont botones;
PFont pregunta;
PFont porcentaje;
PImage background1;
PImage background2;
PImage background3;
PGraphics shadow;
int tiempoPantallaFinal; // Tiempo cuando la pantalla final se muestra
int duracionPantallaFinal = 55000; // 55 segundos para la pantalla final

String textoObjetivo1 = "Nuestras interacciones diarias ante los demás se ven afectadas por los prejuicios sociales que tenemos incorporados.";
String textoObjetivo2 = "Pensamos que la apariencia física afecta otros ámbitos de la vida.";
String textoObjetivo3 = "Por eso, nuestro objetivo es concientizar sobre esto que tenemos tan normalizado.";

SoundFile[] audios = new SoundFile[10];  // Un array para almacenar los archivos de audio

boolean audioReproducido = false; // Controla si ya se ha reproducido el audio para la pregunta actual

void setup() {
  fullScreen();// Ejecuta en pantalla completa
  //size(1280,720);
  //size(480,270);
  println("Directorio de trabajo: " + sketchPath(""));
  
  frameRate(60);

  players = new SoundFile[4];
  players[0] = new SoundFile(this, "bass.wav");
  players[1] = new SoundFile(this, "Piano.wav");
  players[2] = new SoundFile(this, "Wace.wav");
  players[3] = new SoundFile(this, "Wave2.wav");

  pitchOffset = 1.00;
  
  shadow = createGraphics(width, height);

  // Dibujar la sombra en la gráfica
  shadow.beginDraw();
  shadow.noStroke();  
  shadow.fill(0, 0, 0, 50);  // Sombra negra con transparencia
  shadow.rect(width / 2, height * 0.65, width*875/48/100, height*30/6/100);  // Dibujar un rectángulo en la gráfica
  shadow.endDraw();

  // Aplicar desenfoque a la sombra
  shadow.filter(BLUR, 2);  // Aplicar un desenfoque con un radio de 2

  titulo = createFont("Square_Game.otf", height*25/3/100);
  botones = createFont("Electromagnetic_Lungs.otf", height*100/27/100);
  pregunta = createFont("Electromagnetic_Lungs.otf", height*275/54/100);
  porcentaje = createFont("LTAspirerNeue-Regular.otf", height*275/54/100);

  // Cargar cada archivo de audio en su respectivo SoundFile
  String[] nombresAudios = {"LAE_Pregunta_1.2.wav", "LAE_Pregunta_2.wav", "LAE_Pregunta_3.wav", "LAE_Pregunta_4.wav", "LAE_Pregunta_5.wav", "LAE_Pregunta_6.wav", "LAE_Pregunta_7.wav", "LAE_Pregunta_8.wav", "LAE_Pregunta_9.wav", "LAE_Pregunta_10.wav"};
  sonidoBienvenida = new SoundFile(this, "LAE_bienvenida.wav");  // Cargar el archivo de audio

  for (int i = 0; i < audios.length; i++) {
    audios[i] = new SoundFile(this, nombresAudios[i]);
    if (audios[i] == null) {
      println("Error al cargar el archivo de audio: " + nombresAudios[i]);
    } else {
      println("Archivo de audio cargado correctamente: " + nombresAudios[i]);
    }
  }
  
  cargarImagenes(); // Cargar las imágenes

  thread("cargarDelServidor"); // Cargar respuestas desde el servidor en un hilo separado para no bloquear la interfaz
  if (!hiloIniciado) {
    hiloIniciado = true;
    thread("procesarPendientes");
  }

  botonObjetivoX = width / 2 - botonObjetivoAncho/2;
  botonObjetivoY = height / 2 + 50;

  enPantallaBienvenida = true;
  sonidoBienvenida.play();
  textoFinalx = width; // Iniciar fuera del lado izquierdo de la pantalla
}

void draw() {
  background(255);

  //GENERACION DE IMAGEN

  if (enPantallaBienvenida) {
    mostrarPantallaBienvenida(); //CAMBIAR A PANTALLA FINAL PARA CORREGIR PANTALLA FINAL
  } 
  else if (enPantallaInicio) {
    mostrarPantallaInicio(); //CAMBIAR A PANTALLA FINAL PARA CORREGIR PANTALLA FINAL
    if (reproducirMusica==false) {
      reproducirMusica();
      reproducirMusica=true;
    }
  } 
  else if (enPantallaObjetivo) {
    mostrarPantallaObjetivo();
  } 
  else if (enPantallaCreditos) {
    mostrarPantallaCreditos();
  } 
  else if (preguntaActual < preguntas.length) {
    
    // Reproducir el audio solo si se acaba de cambiar de pregunta
    mostrarPregunta();

    if (opcionSeleccionada) {
      // Parar el audio actual
      if (audios[preguntaActual].isPlaying()) {
        audios[preguntaActual].stop(); //detener el audio actual
      }
    }

    if (opcionSeleccionada && millis() - tiempoSeleccion > tiempoEspera) {

      // Pasar a la siguiente pregunta después del tiempo de espera
      preguntaActual++;
      mostrarResultados = false;
      opcionSeleccionada = false;
      opcionSeleccionadaIndex = -1;
      audioReproducido = false;  // Restablecer el estado para la nueva pregunta

    }
  } else {
    mostrarPantallaFinal();
    }
    
  for(int i = 0; i < players.length; i++) {
    players[i].amp(volumen); 
  }
}

void mousePressed() {
  float buttonWidthVolver = width * 875 / 49 / 100;  // Ancho del botón
  float buttonHeightVolver = height * 50 / 9 / 100;  // Alto del botón

  // Coordenadas del centro del botón
  float buttonXVolver = width / 2;   // Centro en X del botón
  float buttonYVolver = height * 0.8; // Centro en Y del botón


  // Tamaños de los botones
  float buttonWidth = width * 875 / 49 / 100;
  float buttonHeight = height * 50 / 9 / 100;

  // Coordenadas del segundo botón
  float button2X = width / 2;
  float button2Y = height * 0.65;

  if (enPantallaBienvenida) {
    enPantallaBienvenida = false; 
    enPantallaInicio = true; 
    // Parar el audio actual
    if (sonidoBienvenida.isPlaying()) {
      sonidoBienvenida.stop(); //detener el audio actual
    }
  } 
  
  else if (enPantallaInicio) {
    if (mouseX > width / 2 - width*875/96/100 && mouseX < width / 2 + width*875/96/100 && mouseY > height * 0.55 - height*25/9/100 && mouseY < height * 0.55 + height*25/9/100) {
      enPantallaInicio = false;
    } else if (mouseX >= button2X - buttonWidth / 2 && mouseX <= button2X + buttonWidth / 2 &&
      mouseY >= button2Y - buttonHeight / 2 && mouseY <= button2Y + buttonHeight / 2) {
      enPantallaObjetivo = true;
      enPantallaInicio = false;
    }
  } 

  // Si se esta en la pantalla del objetivo
  else if (enPantallaObjetivo) {
    if (mouseX >= buttonXVolver - buttonWidthVolver / 2 && mouseX <= buttonXVolver + buttonWidthVolver / 2 && mouseY >= buttonYVolver - buttonHeightVolver / 2 && mouseY <= buttonYVolver + buttonHeightVolver / 2) {
      enPantallaObjetivo = false;
      enPantallaInicio = true;
    }
  }

  else if (!mostrarResultados && preguntaActual < preguntas.length) {
    if (!opcionSeleccionada && !audios[preguntaActual].isPlaying()) {  // Asegurarse de que no se ha seleccionado una opción aún
      for (int i = 0; i < 4; i++) {
        float imgWidth = width*605/48/100; // Ancho fijo para las imágenes
        float imgHeight = height*1045/18/100; // Mantener la relación de aspecto
        float x = (width - (4 * imgWidth +  3*50*margen)) / 2 + i * (imgWidth + margen*50); // Centrar imágenes
        float y = height * 0.3; // Posición vertical de las imágenes
        
        //tocar imagenes
        if (mouseX > x && mouseX < x + imgWidth && mouseY > y && mouseY < y + imgHeight) {
          opcionSeleccionada = true;
          opcionSeleccionadaIndex = i;
          respuestas[preguntaActual][i]++;
          totalRespuestas[preguntaActual]++;
          tiempoSeleccion = millis();

          enviarVoto(preguntaActual, i); // Enviar el voto al servidor

          mostrarResultados = true;
          
          pitchOffset = max(minPitch, pitchOffset - 0.025); // Reducir pitch (más grave)
          updatePitch();  // Actualizar el pitch de los audios
//-------------------------------------------------------------------pitch-------------------------------------------------
          break;
        }
      }
    }
  } 
}

void cargarImagenes() {
  for (int i = 0; i < 10; i++) {
    for (int j = 0; j < 4; j++) {
      opciones[i][j] = loadImage("opcion" + i + "_" + j + ".jpg"); // Imagen normal
      opcionesSeleccionadas[i][j] = loadImage("opcion" + i + "_" + j + "_sel.jpg"); // Imagen seleccionada
      opcionesFinales[i][j] = loadImage("end_" + (i+1) + " (" + (j+1) + ").png"); // Imagen seleccionada
    }
  }
  background1 = loadImage("bg_1.jpg");
  background2 = loadImage("bg_2.jpg");
  background3 = loadImage("bg_3.jpg");
}
void mostrarPantallaBienvenida() {
  background(0); // Fondo negro
  fill(255); // Texto blanco
  textAlign(CENTER, CENTER);
  textFont(pregunta);
  textSize(height*50/9/100);
  text("Hola, bienvenido. Toca para comenzar.", width / 2, height / 2);

  // Si el audio ha terminado de reproducirse
  if (!sonidoBienvenida.isPlaying() && !esperarParaReproducir) {
    if (!sonidoReproducido) {
      // Si es la primera vez que el sonido termina, marcarlo como reproducido
      sonidoReproducido = true;
    } else {
      // Si ya ha sido reproducido al menos una vez, empezar el delay
      tiempoInicio = millis();  // Registrar el tiempo cuando termina el audio
      esperarParaReproducir = true;  // Iniciar el estado de espera para el siguiente ciclo
    }
  }

  // Si estamos en espera y han pasado 15 segundos después del primer ciclo
  if (esperarParaReproducir && millis() - tiempoInicio >= 15000) {
    sonidoBienvenida.play();  // Reproducir el archivo de audio nuevamente
    esperarParaReproducir = false;  // Reiniciar el estado de espera
  }
}

void mostrarPantallaObjetivo() {
  // Fondo
  image(background3, 0, 0, width, height);
  textAlign(CENTER, CENTER);
  fill(0);
  // Titulo
  textFont(titulo);
  text("¿Quién fue?", width/2, height * 0.2);
  strokeWeight(2);
  stroke(0);
  line(width*0.4,height*0.26,width*0.6,height*0.26);
  // Texto OBJETIVO
  textFont(pregunta);
  text("OBJETIVO", width/2, height * 0.3);
  // Texto largo
  textFont(botones);
  text(textoObjetivo1, width/2, height * 0.45, width * 0.6, height);
  text(textoObjetivo2, width/2, height * 0.55, width * 0.6, height);
  text(textoObjetivo3, width/2, height * 0.65, width * 0.6, height);

  // Botón "Volver"
  image(shadow, -width*875/96/100, height*67/5/100);
  fill(0);
  noStroke();
  rect(width / 2, height * 0.8, width*875/49/100, height*50/9/100);
  textFont(botones);
  textSize(height*100/27/100);
  fill(255);
  text("MENÚ", width/2, height * 0.8);
}

void mostrarPantallaInicio() {

  image(background1, 0, 0, width, height);
  fill(0);
  textAlign(CENTER, CENTER);
  textFont(titulo);
  text("¿Quién fue?", width / 2, height * 0.4);
  fill(255);
  rectMode(CENTER);
  noStroke();

  textFont(botones);
  // Botón "Comenzar"
  image(shadow, -width*875/96/100, -height*200/17/100);
  rect(width / 2, height * 0.55, width*875/49/100, height*50/9/100);
  textSize(height*100/27/100);
  fill(0);
  text("INICIAR", width/2, height * 0.55);

  // Botón "Objetivo"
  fill(255);
  image(shadow, -width*875/96/100, -height*200/115/100);
  rect(width / 2, height * 0.65, width*875/49/100, height*50/9/100);
  fill(0);
  text("OBJETIVO", width/2, height * 0.65);
}

void mostrarPregunta() {

  // Reproducir el audio correspondiente a la pregunta actual
  if (!audioReproducido) { // Asegurarse de que el audio no se ha reproducido aún
    audios[preguntaActual].play();  // Reproduce el archivo de audio correspondiente
    audioReproducido = true; // Marcar que el audio ya fue reproducido
    println("Reproduciendo audio para la pregunta: " + (preguntaActual + 1)); // Muestra un log de que se reprodujo el audio por pregunta

  }
  background(255);
  stroke(0);
  noFill();
  beginShape();
  vertex(0, height * 0.1);
  vertex(width, height * 0.1);
  vertex(width, height * 0.2);
  vertex(0, height * 0.2);
  endShape(CLOSE);
  noStroke();
  fill(227, 244, 255);
  beginShape();
  vertex(0, height / 2);
  vertex(width, height / 2);
  vertex(width, height);
  vertex(0, height);
  endShape(CLOSE);
  fill(0);
  textAlign(CENTER, CENTER);
  textFont(pregunta);
  text(preguntas[preguntaActual], width / 2, height * 0.15); // Centrar el texto de la pregunta
  rectMode(CORNER);

  float barraProgreso = map(preguntaActual, 0, 10, 0, width-margen*10);
  float barraAltura = width*25/16/100;
  float barraMargenY = height * 0.05 - barraAltura/2;
  float barraMargenX = width*95/96/100;
  
  fill(255);
  stroke(217);
  strokeWeight(3);
  rect(barraMargenX, barraMargenY, width-barraMargenX*2, barraAltura);
  
  fill(217);
  rect(barraMargenX, barraMargenY, barraProgreso, barraAltura);
  
  strokeWeight(1);  
  
  int total = totalRespuestas[preguntaActual]; // Total de respuestas para la pregunta actual

  for (int i = 0; i < 4; i++) {
    float imgWidth = width*605/48/100; // Ancho fijo para las imágenes
    float imgHeight = height*1045/18/100; // Mantener la relación de aspecto
    float x = (width - (4 * imgWidth +  3*50*margen)) / 2 + i * (imgWidth + margen*50); // Centrar imágenes
    float y = height * 0.3; // Posición vertical de las imágenes

    // Si se seleccionó una opción, mostrar la imagen seleccionada
    if (mostrarResultados) {
      image(opcionesSeleccionadas[preguntaActual][i], x, y + height*25/2/100, imgWidth, height*410/9/100); // Mostrar imagen seleccionada
      
      // Agregar borde negro a la imagen
      stroke(0); // Color del borde
      strokeWeight(1.2); // Grosor del borde
      noFill(); // Sin relleno para el borde
      rect(x, y + height*25/2/100, imgWidth, height*410/9/100); // Dibujar el rectángulo que representa el borde
    } else {
      image(opciones[preguntaActual][i], x, y, imgWidth, imgHeight); // Mostrar imagen normal
      
      // Agregar borde negro a la imagen
      stroke(0); // Color del borde
      strokeWeight(1.2); // Grosor del borde
      noFill(); // Sin relleno para el borde
      rect(x, y, imgWidth, imgHeight); // Dibujar el rectángulo que representa el borde
    }
     
    if (mostrarResultados) {
      fill(0);
      textFont(porcentaje);
      textSize(height*25/6/100);

      // Calcular porcentaje de votos para esta opción
      int porcentaje = total > 0 ? round((float) respuestas[preguntaActual][i] / total * 100) : 0;

      // Evitar mostrar valores incorrectos cuando total = 0
      if (respuestas[preguntaActual][i] > 0 && total == 0) {
        porcentaje = 100;
      }

      text(porcentaje + "%", x + imgWidth / 2, y - height*325/54/100);

      // Dibujar la barra vertical
      float barraAncho = imgWidth; // Ancho de la barra igual al ancho de la imagen
      float barraX = x; // Centrar la barra horizontalmente sobre la imagen
      float barraY = y; // Empieza en la parte superior de la imagen
      float barraAlto = map(porcentaje, 0, 100, 0, height*775/54/100); // Altura de   la barra en función del porcentaje
      rectMode(CORNER);
      fill(0, 150, 255); // Color de la barra (puedes cambiarlo)
      stroke(0);
      noFill();
      rect(barraX, barraY - barraAlto + height*100/9/100, barraAncho, barraAlto); // Dibujar la barra vertical
    }
  }
}

void mostrarPantallaCreditos(){

}

void mostrarPantallaFinal() {
  
  background(255); // Fondo blanco
  float aspectRatio = 717.0 / 484.0;
  float imgWidth = width/15; // Ancho de las imágenes 
  float imgHeight = imgWidth*aspectRatio; // Mantener la relación de aspecto (484:717)
  
  if (!pantallaFinalMostrada) {
    thread("cargarDelServidor");
    pantallaFinalMostrada = true;
    tiempoPantallaFinal = millis(); // Guardar el tiempo cuando se muestra la pantalla final
  }
  
  for (int i = 0; i < 10; i++){ 
      for (int k = 0; k < 4; k++) {
        float ancho = width/11;
        float alto = height/5;
        
        float x = ( i*ancho); // Calcular posición X 
        float y = (k*alto); // Calcular posición Y
        
        image(opcionesFinales[i][k], x+(2*ancho-imgWidth)/2, y+alto/2, imgWidth, imgHeight);
        
        if (i>0){
          line(x+ancho/2, 0, x+ancho/2, height);
        }
        
        //CALCULO DE PORCENTAJE
        
        // Calcular el total de respuestas para la pregunta actual
        int total = totalRespuestas[i];
        
        // Calcular el porcentaje para esta opción
        int prcentaje = total > 0 ? round((float) respuestas[i][k] / total * 100) : 0;
        
        // Evitar mostrar valores incorrectos cuando total = 0
        if (prcentaje > 0 && total == 0) {
        prcentaje = 100;
        }
        
        textAlign(CENTER,TOP);
        textFont(porcentaje);
        textSize(width*5/6/100);
        fill(0);
        text(prcentaje + "%", x+ancho, y+6*alto/10);
        
        fill(255);    
        stroke(0);
        
        rect(x+(2*ancho-imgWidth)/2, y+alto/2+imgHeight+(height*((3*100)/height)/100), imgWidth, (width*((20*100)/width)/100));
        
        float barraPorcentajeFinal = map(prcentaje, 0, 100 , 0, imgWidth);  
        fill(0);
        rect(x+(2*ancho-imgWidth)/2, y+alto/2+imgHeight+(height*((3*100)/height)/100), barraPorcentajeFinal, (width*((20*100)/width)/100));
      }
    }
  
  fill(255);
  stroke(255);
  rect(0, height-12, width, -40);
    
    
  fill(0);
  textAlign(LEFT, BOTTOM);
  textFont(pregunta);
  textSize(24);
  
  textoFinalx -= 10;
  
  text(textoFinal, textoFinalx, height-20);
    
    // Comprobar si han pasado 15 segundos
    if (millis() - tiempoPantallaFinal > duracionPantallaFinal) {
    // Detener los audios cuando se cierre el programa
      for (int i = 0; i < players.length; i++) {
        players[i].stop();
      }
    preguntaActual = 0; // Reiniciar las preguntas
    
    reproducirMusica=false;
    pantallaFinalMostrada = false; // Restablecer para la próxima vez
    setup();
  }
      
  }

void reproducirMusica(){
  for (int i = 0; i < players.length; i++) {
    players[i].loop();  // Iniciar el bucle de cada archivo
  }
}

void updatePitch() {
  // Cambiar la velocidad de reproducción de cada archivo de audio
  for (int i = 0; i < players.length; i++) {
    players[i].rate(pitchOffset);  // Cambiar la velocidad de reproducción según el pitchOffset
  }
}

void stop() {
  // Detener los audios cuando se cierre el programa
  for (int i = 0; i < players.length; i++) {
    players[i].stop();
  }
  
  super.stop();
}
