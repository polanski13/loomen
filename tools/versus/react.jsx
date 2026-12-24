import { memo, useCallback, useState } from 'react';
import { createRoot } from 'react-dom/client';
import { flushSync } from 'react-dom';

const people = ['Nina Farrow', 'Trail Runners', 'Font Nerds', 'Leo Marsh', 'Night Trains', 'Yara Holm', 'Book Club', 'Iris Vale', 'Coffee Notes', 'Pavel Reed', 'Map Makers', 'Studio Desk', 'June Abbot', 'Garden Plot'];
const lines = ['See you by the north gate', 'The new build feels much lighter', 'Can you send the sketch again?', 'Tickets are booked for Friday', 'Thanks, that fixed it', 'I left the keys with the neighbour', 'Three more pages and it is done', 'Who has the big tripod?', 'Rain until noon, then clear', 'Moved the meeting to ten'];
const days = ['Now', '12:40', '11:05', 'Tue', 'Mon', 'Sun', 'Sat'], who = n => people[n * 5 % people.length], initials = name => name.split(' ').map(word => word[0]).join('');

const Row = memo(({ n, chosen, choose }) => (
  <div className={chosen ? 'row chosen' : 'row'} onClick={() => choose(n)}>
    <div className="cover" style={{ backgroundImage: `linear-gradient(hsl(${n * 47 % 360} 75% 68%), hsl(${(n * 47 + 24) % 360} 70% 52%))` }}>{initials(who(n))}</div>
    <div className="body">
      <div className="line"><b>{who(n)}</b><time>{days[Math.min(Math.floor(n / 3), 6)]}</time></div>
      <div className="line">
        {n % 9 === 2 ? <span className="typing"><s /><s /><s />typing</span> : <span>{lines[n * 7 % lines.length]}</span>}
        {n % 4 === 1 && !chosen && <i>{n % 17 + 1}</i>}
      </div>
    </div>
  </div>
));

const App = () => {
  const [chosen, choose] = useState(1), [total, count] = useState(1000), [tab, turn] = useState(0), pick = useCallback(n => choose(n), []);
  globalThis.act = (name, value) => flushSync(() => (name === 'chosen' ? choose : count)(value));
  return (
    <>
      <main><h1>Inbox</h1>{Array.from({ length: total }, (_, n) => <Row key={n} n={n} chosen={n === chosen} choose={pick} />)}</main>
      <nav>{['Inbox', 'Calls', 'Files', 'You'].map((name, at) => <button key={name} className={at === tab ? 'on' : ''} onClick={() => turn(at)}><svg viewBox="0 0 22 22"><rect x="3" y="5" width="16" height="12" rx="3" /></svg>{name}</button>)}</nav>
    </>
  );
};
createRoot(document.getElementById('root')).render(<App />);
const look = () => document.querySelector('.row') ? requestAnimationFrame(() => setTimeout(() => performance.mark('seen'))) : setTimeout(look);
look();
