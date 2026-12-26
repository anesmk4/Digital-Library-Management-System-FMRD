SELECT m.member_id, m.email, m.first_name, m.last_name, SUM(p.amount) total_amount FROM members m LEFT JOIN loans l ON m.member_id=l.member_id JOIN penalties p ON l.loan_id=p.loan_id WHERE p.is_paid=false GROUP BY m.member_id ORDER BY total_amount DESC;

SELECT b.book_id, b.title, cat.name, p.name, COUNT(c.copy_id) num_Of_Copies FROM books b JOIN categories cat ON b.category_id=cat.category_id JOIN publisher p ON b.publisher_id=p.publisher_id JOIN copies c ON b.book_id=c.book_id GROUP BY b.book_id, b.title, cat.name, p.name HAVING COUNT(c.copy_id) > 1;
