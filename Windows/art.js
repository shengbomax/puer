'use strict'
;(function(){
  const icons={
    back:'M15 5l-7 7 7 7',next:'M9 5l7 7-7 7',down:'M5 9l7 7 7-7',
    home:'M2 11L12 3l10 8M5 9v12h14V9M10 21v-7h4v7',
    find:'M18 10a8 8 0 1 1-16 0 8 8 0 1 1 16 0M16 16l6 6',
    options:'M3 6h4m4 0h10M3 12h11m4 0h3M3 18h6m4 0h8M7 6a2 2 0 1 0 4 0 2 2 0 1 0-4 0M14 12a2 2 0 1 0 4 0 2 2 0 1 0-4 0M9 18a2 2 0 1 0 4 0 2 2 0 1 0-4 0',
    spark:'M12 4l2.5 7L21 13l-6.5 2-2.5 7-2-7-7-2 7-2zM5 1v6M2 4h6',
    tray:'M3 12l4-8h10l4 8v8H3zM3 12h6l1 3h4l1-3h6',
    update:'M20 5v5h-5M4 19v-5h5M4 10a8 8 0 0 1 15-3l1 3M20 14a8 8 0 0 1-15 3l-1-3',
    message:'M5 4h14q2 0 2 2v10q0 2-2 2h-7l-5 4v-4H5q-2 0-2-2V6q0-2 2-2z',
    plus:'M2 12a10 10 0 1 0 20 0 10 10 0 1 0-20 0M7 12h10M12 7v10',
    enter:'M20 5v10H4m5-5-5 5 5 5',lock:'M5 10h14v11H5zM8 10V7a4 4 0 0 1 8 0v3',
    report:'M15 21H5V3h10l4 4v4M9 8h4m-4 4h2M14 16a3.5 3.5 0 1 0 7 0 3.5 3.5 0 1 0-7 0M20 19l3 3',
    globe:'M2 12a10 10 0 1 1 20 0 10 10 0 1 1-20 0M2 12h20M12 2q-8 10 0 20 8-10 0-20',
    open:'M11 4H4v16h16v-7M14 3h7v7M10 14L21 3',reader:'M2 4h20v16H2zM2 9h20M9 9v11M5 6.5h.1m2 0h.1',
    folder:'M2 5h8l2 2h10v13H2zM2 10h20',copy:'M8 8h13v13H8zM16 8V3H3v13h5',
    book:'M12 6Q8 3 2 5v15q6-2 10 1 4-3 10-1V5q-6-2-10 1v15'
  }
  const marks={
    openai:'M12 2L21 7v10l-9 5-9-5V7zM8 9l4-2 4 2v5l-4 2-4-2zM12 2v5m9 10-5-3M3 17l5-3',
    gemini:'M12 2c0 6-4 10-10 10 6 0 10 4 10 10 0-6 4-10 10-10-6 0-10-4-10-10z',
    qwen:'M7 18a5 5 0 1 1 0-10 6 6 0 0 1 11 2 4 4 0 0 1 0 8H7z',
    doubao:icons.message,
    deepseek:'M2 7q3-4 7 0t7 0 6 0M2 12q3-4 7 0t7 0 6 0M2 17q3-4 7 0t7 0 6 0',
    custom:icons.options
  }
  function graphic(shape){
    const svg=document.createElementNS('http://www.w3.org/2000/svg','svg')
    svg.setAttribute('viewBox','0 0 24 24');svg.setAttribute('aria-hidden','true')
    const path=document.createElementNS(svg.namespaceURI,'path')
    path.setAttribute('d',shape);svg.append(path);return svg
  }
  window.serviceMark=key=>graphic(marks[key])
  for (const el of document.querySelectorAll('[data-icon]'))el.prepend(graphic(icons[el.dataset.icon]))
  // The loading mark is drawn locally and uses no remote artwork.
  document.getElementById('detective').innerHTML=`<svg viewBox="0 0 150 150" aria-hidden="true" class="motion">
    <circle cx="75" cy="75" r="65" stroke="#526562" stroke-width="1" fill="none" stroke-dasharray="1 6"/>
    <g class="turn"><path d="M75 10a65 65 0 0 1 62 45" stroke="#d9a86c" fill="none" stroke-width="2.5" stroke-linecap="round"/>
    <circle cx="137" cy="55" r="3.5" fill="#edcf97"/></g>
    <g class="sleuth" stroke-linejoin="round" stroke="#adbbb1" stroke-width="2">
      <path d="M34 115Q35 100 55 89L43 78L58 74V53H94L87 80L100 95L111 115Z" fill="#0e1a1b"/>
      <path d="M53 82L72 111L83 90M58 90L42 96L62 115" stroke="#8d9d97" fill="none"/>
      <path fill="#bd8249" stroke="#e6b87e" d="M37 61L48 51Q48 32 69 28Q91 27 99 51L113 57Q85 55 37 65Z"/>
      <path d="M48 51L99 51M68 29Q56 39 57 51M73 29Q87 38 87 51M65 27Q69 22 74 27" stroke="#52371f" fill="none"/>
      <g class="glass" stroke="#e6c38a"><circle cx="104" cy="75" r="16" fill="#294744"/><path d="M94 88L80 108" stroke-width="6" stroke-linecap="round"/><path d="M94 73q2-7 10-8" fill="none" stroke-width="2"/></g>
    </g></svg>`
})()
