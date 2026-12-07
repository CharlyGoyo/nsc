// La revolución industrial y sus consecuencias han sido un desastre para el rendimiento web

document.addEventListener('DOMContentLoaded', () => {
	const form = document.querySelector('[data-form="boletin"]');
	if (!form) return;

	const box = document.getElementById('turnstile-box');
	const msg = document.createElement('p');
	msg.style.display = 'none';
	msg.style.borderRadius = '20px';
	msg.style.width = '100%';
	msg.style.color = 'white';
	msg.className = 'p1';
	msg.alignSelf = 'end';
	form.appendChild(msg);

	let widgetId = null;

	window.onTurnstileReady = () => {
		widgetId = window.turnstile.render(box, {
			sitekey: '0x4AAAAAAGdInGK5gA8feO1h',
			callback: () => form.requestSubmit(),
		});
	};

	form.addEventListener('submit', async (e) => {
		e.preventDefault();

		if (!window.turnstile) {
			if (!document.getElementById('cf-ts')) {
				const s = document.createElement('script');
				s.id = 'cf-ts';
				s.src = 'https://challenges.cloudflare.com/turnstile/v0/api.js?onload=onTurnstileReady&render=explicit';
				document.head.appendChild(s);
			}
			return;
		}

		const token = form.querySelector('[name="cf-turnstile-response"]')?.value;
		if (!token) {
			window.turnstile.execute(widgetId);
			return;
		}

		const res = await fetch(form.action, {
			method: form.method,
			headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
			body: new URLSearchParams(new FormData(form)),
		});
		const data = await res.json().catch(() => ({}));

		msg.style.color = res.ok ? 'white' : 'red';
		msg.textContent = res.ok ? 'Formulario enviado.' : (data.error || `Error (${res.status}).`);
		msg.style.display = 'flex';

		if (res.ok) {
			form.reset();
			window.turnstile.reset(widgetId);
		}
	});
});
