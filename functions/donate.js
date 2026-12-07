export async function onRequestPost(request, env, ctx) {
	const url = new URL(request.url).origin;

	const params = new URLSearchParams({
		mode:												'payment',
		success_url:										`${url}/donaciones?success=true`,
		cancel_url:											`${url}/donaciones?success=false`,
		locale:												'auto',
		'adaptive_pricing[enabled]':    					true,
		'line_items[0][quantity]':              			1,
		'line_items[0][price]':                 			'price_1UhWOQKxW3EJJngYAYn4ylrL'

	});

	const res = await fetch('https://api.stripe.com/v1/checkout/sessions', {
		method: 'POST',
		headers: {
			'Authorization': `Bearer ${env.STRIPE_API_KEY}`
		},
		body: params
	});

	const session = await res.json();
	if (!res.ok || !session.url) {
		return new Response(JSON.stringify({ error: session.error?.message || "Error al crear la sesión de Stripe" }), { status: 500 });
	}

	return Response.redirect(session.url, 303);
}
